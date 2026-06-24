(require 'cl-lib)
(require 'life)

(defcustom life-xrepl-host "127.0.0.1"
  "Host of the xrepl server (TCP backend)."
  :type 'string :group 'life)

(defcustom life-xrepl-port 7888
  "Port of the xrepl server (TCP backend)."
  :type 'integer :group 'life)

(defcustom life-xrepl-socket nil
  "Path to an xrepl UNIX domain socket.
When non-nil, the UNIX socket is used instead of TCP, and no token is
required (xrepl authenticates UNIX sockets by file permissions)."
  :type '(choice (const :tag "Use TCP" nil) file)
  :group 'life)

(defcustom life-xrepl-token-file "~/.xrepl/auth.token"
  "File holding the xrepl TCP authentication token."
  :type 'file :group 'life)

(defcustom life-xrepl-timeout 10
  "Seconds to wait for a synchronous xrepl response."
  :type 'number :group 'life)

;;;; Minimal MessagePack codec :)

(defun life-xrepl--u8 (n)  (unibyte-string (logand n #xff)))
(defun life-xrepl--u16 (n) (unibyte-string (logand (ash n -8) #xff) (logand n #xff)))
(defun life-xrepl--u32 (n)
  (unibyte-string (logand (ash n -24) #xff) (logand (ash n -16) #xff)
                  (logand (ash n -8) #xff)  (logand n #xff)))
(defun life-xrepl--u64 (n)
  (concat (life-xrepl--u32 (ash n -32)) (life-xrepl--u32 (logand n #xffffffff))))

(defun life-xrepl--encode (obj)
  "Encode OBJ to a unibyte MessagePack string.
Supported: nil, t, integers, strings, vectors (arrays), and alists with
string keys (maps)."
  (cond
   ((null obj) (unibyte-string #xc0))
   ((eq obj t) (unibyte-string #xc3))
   ((integerp obj) (life-xrepl--encode-int obj))
   ((stringp obj) (life-xrepl--encode-str obj))
   ((and (consp obj) (consp (car obj))) (life-xrepl--encode-map obj))
   ((vectorp obj) (life-xrepl--encode-array obj))
   ((listp obj) (life-xrepl--encode-array (vconcat obj)))
   (t (error "life-xrepl: cannot encode %S" obj))))

(defun life-xrepl--encode-int (n)
  (cond
   ((and (>= n 0) (< n 128)) (life-xrepl--u8 n))
   ((and (< n 0) (>= n -32)) (life-xrepl--u8 (logand n #xff)))
   ((and (>= n 0) (< n 256)) (concat (unibyte-string #xcc) (life-xrepl--u8 n)))
   ((and (>= n 0) (< n 65536)) (concat (unibyte-string #xcd) (life-xrepl--u16 n)))
   ((and (>= n 0) (< 4294967296)) (concat (unibyte-string #xce) (life-xrepl--u32 n)))
   ((>= n 0) (concat (unibyte-string #xcf) (life-xrepl--u64 n)))
   (t (concat (unibyte-string #xd3) (life-xrepl--u64 (logand n #xffffffffffffffff))))))

(defun life-xrepl--encode-str (s)
  (let* ((bytes (encode-coding-string s 'utf-8 t))
         (len (length bytes)))
    (concat
     (cond
      ((< len 32) (unibyte-string (logior #xa0 len)))
      ((< len 256) (concat (unibyte-string #xd9) (life-xrepl--u8 len)))
      ((< len 65536) (concat (unibyte-string #xda) (life-xrepl--u16 len)))
      (t (concat (unibyte-string #xdb) (life-xrepl--u32 len))))
     bytes)))

(defun life-xrepl--encode-array (vec)
  (let ((len (length vec)))
    (apply #'concat
           (cond
            ((< len 16) (unibyte-string (logior #x90 len)))
            ((< len 65536) (concat (unibyte-string #xdc) (life-xrepl--u16 len)))
            (t (concat (unibyte-string #xdd) (life-xrepl--u32 len))))
           (mapcar #'life-xrepl--encode (append vec nil)))))

(defun life-xrepl--encode-map (alist)
  (let ((len (length alist)))
    (apply #'concat
           (cond
            ((< len 16) (unibyte-string (logior #x80 len)))
            ((< len 65536) (concat (unibyte-string #xde) (life-xrepl--u16 len)))
            (t (concat (unibyte-string #xdf) (life-xrepl--u32 len))))
           (mapcar (lambda (kv)
                     (concat (life-xrepl--encode (car kv))
                             (life-xrepl--encode (cdr kv))))
                   alist))))

;; Decoder: each function takes (STR I) and returns (VALUE . NEXT-I).

(defun life-xrepl--rd-uint (str i n)
  "Read N big-endian bytes from STR at I; return (UINT . NEXT-I)."
  (let ((v 0))
    (dotimes (k n) (setq v (logior (ash v 8) (aref str (+ i k)))))
    (cons v (+ i n))))

(defun life-xrepl--rd-int (str i n)
  "Read N big-endian bytes as a signed integer."
  (pcase-let ((`(,v . ,j) (life-xrepl--rd-uint str i n)))
    (let ((bits (* 8 n)))
      (cons (if (>= v (ash 1 (1- bits))) (- v (ash 1 bits)) v) j))))

(defun life-xrepl--rd-str (str i len)
  (cons (decode-coding-string (substring str i (+ i len)) 'utf-8)
        (+ i len)))

(defun life-xrepl--rd-seq (str i count reader)
  "Read COUNT items from STR at I using READER; return (LIST . NEXT-I)."
  (let ((acc '()))
    (dotimes (_ count)
      (pcase-let ((`(,v . ,j) (funcall reader str i)))
        (push v acc) (setq i j)))
    (cons (nreverse acc) i)))

(defun life-xrepl--decode-at (str i)
  "Decode one MessagePack value from STR at index I.
Return (VALUE . NEXT-I).  Maps decode to alists with string keys."
  (let ((b (aref str i)) (i (1+ i)))
    (cond
     ((< b #x80) (cons b i))                                   ; positive fixint
     ((>= b #xe0) (cons (- b 256) i))                          ; negative fixint
     ((= b #xc0) (cons nil i))                                 ; nil
     ((= b #xc2) (cons nil i))                                 ; false
     ((= b #xc3) (cons t i))                                   ; true
     ((<= #xa0 b #xbf) (life-xrepl--rd-str str i (logand b #x1f)))   ; fixstr
     ((<= #x90 b #x9f)                                          ; fixarray
      (life-xrepl--rd-seq str i (logand b #x0f) #'life-xrepl--decode-at))
     ((<= #x80 b #x8f) (life-xrepl--decode-map str i (logand b #x0f))) ; fixmap
     ((= b #xcc) (life-xrepl--rd-uint str i 1))
     ((= b #xcd) (life-xrepl--rd-uint str i 2))
     ((= b #xce) (life-xrepl--rd-uint str i 4))
     ((= b #xcf) (life-xrepl--rd-uint str i 8))
     ((= b #xd0) (life-xrepl--rd-int str i 1))
     ((= b #xd1) (life-xrepl--rd-int str i 2))
     ((= b #xd2) (life-xrepl--rd-int str i 4))
     ((= b #xd3) (life-xrepl--rd-int str i 8))
     ((memq b '(#xd9 #xc4))                                     ; str8 / bin8
      (pcase-let ((`(,n . ,j) (life-xrepl--rd-uint str i 1)))
        (life-xrepl--rd-str str j n)))
     ((memq b '(#xda #xc5))                                     ; str16 / bin16
      (pcase-let ((`(,n . ,j) (life-xrepl--rd-uint str i 2)))
        (life-xrepl--rd-str str j n)))
     ((memq b '(#xdb #xc6))                                     ; str32 / bin32
      (pcase-let ((`(,n . ,j) (life-xrepl--rd-uint str i 4)))
        (life-xrepl--rd-str str j n)))
     ((= b #xdc)                                                ; array16
      (pcase-let ((`(,n . ,j) (life-xrepl--rd-uint str i 2)))
        (life-xrepl--rd-seq str j n #'life-xrepl--decode-at)))
     ((= b #xdd)                                                ; array32
      (pcase-let ((`(,n . ,j) (life-xrepl--rd-uint str i 4)))
        (life-xrepl--rd-seq str j n #'life-xrepl--decode-at)))
     ((= b #xde)                                                ; map16
      (pcase-let ((`(,n . ,j) (life-xrepl--rd-uint str i 2)))
        (life-xrepl--decode-map str j n)))
     ((= b #xdf)                                                ; map32
      (pcase-let ((`(,n . ,j) (life-xrepl--rd-uint str i 4)))
        (life-xrepl--decode-map str j n)))
     (t (error "life-xrepl: unsupported msgpack byte #x%02x" b)))))

(defun life-xrepl--decode-map (str i count)
  "Decode COUNT key/value pairs from STR at I into an alist."
  (let ((acc '()))
    (dotimes (_ count)
      (pcase-let* ((`(,k . ,j) (life-xrepl--decode-at str i))
                   (`(,v . ,j2) (life-xrepl--decode-at str j)))
        (push (cons k v) acc) (setq i j2)))
    (cons (nreverse acc) i)))

(defun life-xrepl-decode (bytes)
  "Decode a complete MessagePack message in unibyte string BYTES."
  (car (life-xrepl--decode-at bytes 0)))

;;;; ------------------------------------------------------------------
;;;; Connection and framing
;;;; ------------------------------------------------------------------

(defvar life-xrepl--process nil "Current xrepl network process.")
(defvar life-xrepl--rbuf "" "Accumulated unibyte receive buffer.")
(defvar life-xrepl--pending (make-hash-table :test 'equal)
  "Map of message id -> callback awaiting a response.")
(defvar life-xrepl--counter 0 "Monotonic message id counter.")

(defun life-xrepl--token ()
  "Return the saved TCP auth token string, or nil."
  (let ((f (expand-file-name life-xrepl-token-file)))
    (when (file-readable-p f)
      (string-trim (with-temp-buffer (insert-file-contents f) (buffer-string))))))

(defun life-xrepl--filter (_proc chunk)
  "Accumulate CHUNK and dispatch every complete framed message."
  ;; The process uses `binary' coding, so CHUNK is already unibyte.
  (setq life-xrepl--rbuf (concat life-xrepl--rbuf chunk))
  (let ((go t))
    (while (and go (>= (length life-xrepl--rbuf) 4))
      (let ((len (car (life-xrepl--rd-uint life-xrepl--rbuf 0 4))))
        (if (< (length life-xrepl--rbuf) (+ 4 len))
            (setq go nil)                              ; wait for more bytes
          (let ((payload (substring life-xrepl--rbuf 4 (+ 4 len))))
            (setq life-xrepl--rbuf (substring life-xrepl--rbuf (+ 4 len)))
            (condition-case err
                (life-xrepl--dispatch (life-xrepl-decode payload))
              (error (message "life-xrepl: decode error: %S" err)))))))))

(defun life-xrepl--dispatch (msg)
  "Route decoded response MSG to its waiting callback by id."
  (let* ((id (cdr (assoc "id" msg)))
         (cb (gethash id life-xrepl--pending)))
    (when cb
      (remhash id life-xrepl--pending)
      (funcall cb msg))))

(defun life-xrepl-connected-p ()
  "Return non-nil when the xrepl connection is live."
  (and life-xrepl--process (process-live-p life-xrepl--process)))

;;;###autoload
(defun life-xrepl-connect ()
  "Connect to the xrepl server per the `life-xrepl-*' customs."
  (interactive)
  (when (life-xrepl-connected-p) (delete-process life-xrepl--process))
  (setq life-xrepl--rbuf "")
  (clrhash life-xrepl--pending)
  (setq life-xrepl--process
        (if life-xrepl-socket
            (make-network-process
             :name "life-xrepl" :family 'local
             :remote (expand-file-name life-xrepl-socket)
             :coding 'binary :filter #'life-xrepl--filter)
          (make-network-process
           :name "life-xrepl" :host life-xrepl-host :service life-xrepl-port
           :coding 'binary :filter #'life-xrepl--filter)))
  (message "life-xrepl: connected to %s"
           (or life-xrepl-socket (format "%s:%d" life-xrepl-host life-xrepl-port)))
  life-xrepl--process)

(defun life-xrepl--ensure ()
  (or (and (life-xrepl-connected-p) life-xrepl--process)
      (life-xrepl-connect)))

(defun life-xrepl--send (msg callback)
  "Send alist MSG (with an id added) to xrepl; call CALLBACK on its reply."
  (let* ((proc (life-xrepl--ensure))
         (id (format "life-%d" (cl-incf life-xrepl--counter)))
         (token (and (not life-xrepl-socket) (life-xrepl--token)))
         (full (append `(("id" . ,id)) msg
                       (when token `(("token" . ,token)))))
         (body (life-xrepl--encode full)))
    (puthash id callback life-xrepl--pending)
    (process-send-string proc (concat (life-xrepl--u32 (length body)) body))
    id))

;;;###autoload
(defun life-xrepl-eval-sync (code)
  "Send CODE to xrepl for evaluation and return the result string.
Signals on timeout or server error."
  (let ((proc (life-xrepl--ensure))
        (done nil) (result nil))
    (life-xrepl--send
     `(("op" . "eval") ("code" . ,code))
     (lambda (msg) (setq done t result msg)))
    (with-timeout (life-xrepl-timeout
                   (error "life-xrepl: evaluation timed out"))
      (while (not done) (accept-process-output proc 0.1)))
    (let ((status (cdr (assoc "status" result))))
      (if (member status '("error" error))
          (let ((e (cdr (assoc "error" result))))
            (format "error: %s" (or (cdr (assoc "message" e)) e)))
        (or (cdr (assoc "value" result)) "")))))

(provide 'life-xrepl)
