;;; frame-test.el --- Tests for named frames -*- lexical-binding: t -*-

(require 'test-helper)
(vs_test/load "vs_frame/")

(ert-deftest frame/rename-in-state ()
  "Only windows showing the old buffer change, and their other data stays."
  (let ((state (copy-tree '((leaf (buffer "a" (point . 5)))
                            (leaf (buffer "b" (point . 9)))
                            (note . "a")))))
    (vs_frame/rename-in-state state "a" "a<2>")
    (should (equal state '((leaf (buffer "a<2>" (point . 5)))
                           (leaf (buffer "b" (point . 9)))
                           (note . "a"))))))

(ert-deftest frame/name-saves-layout ()
  (let ((vs_frame/saved nil)
        (old (frame-parameter nil 'name)))
    (unwind-protect
        (progn
          (vs_frame/name "one")
          (should (eq (vs_frame/find "one") (selected-frame)))
          (vs_frame/name "two")
          (should (equal (mapcar #'car vs_frame/saved) '("two")))
          (should-error (vs_frame/name "") :type 'user-error))
      (set-frame-name old))))

(ert-deftest frame/forget ()
  (let ((vs_frame/saved (list (list "one") (list "two"))))
    (vs_frame/forget "one")
    (should (equal vs_frame/saved '(("two"))))))

(ert-deftest frame/restore-buffer-reopens-file ()
  (let ((file (make-temp-file "frame-test-")) buffer)
    (unwind-protect
        (progn
          (setq buffer (vs_frame/restore-buffer (list :name "x" :file file)))
          (should (equal (file-truename (buffer-file-name buffer))
                         (file-truename file))))
      (when (bufferp buffer) (kill-buffer buffer))
      (delete-file file))))

(ert-deftest frame/restore-buffer-reopens-dired ()
  (let ((buffer (vs_frame/restore-buffer
                 (list :name "x" :dir temporary-file-directory :mode 'dired-mode))))
    (unwind-protect
        (with-current-buffer buffer
          (should (derived-mode-p 'dired-mode)))
      (kill-buffer buffer))))

(ert-deftest frame/restore-buffer-gives-up ()
  "Deleted files, missing directories and special buffers are dropped."
  (dolist (record '((:name "x" :file "/no/such/file" :dir "/" :mode text-mode)
                    (:name "x" :dir "/no/such/dir/" :mode dired-mode)
                    (:name "*Help*" :dir "/" :mode help-mode)))
    (should-not (vs_frame/restore-buffer record))))
