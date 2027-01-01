;;; test-helper.el --- Load functions from basic.org for tests -*- lexical-binding: t -*-

;; basic.org tangles to ~/.emacs.el, the live config.  Tests tangle a copy
;; into a temp directory instead, and load only the functions they need, so
;; no packages, network or server are involved.

(require 'ert)
(require 'cl-lib)
(require 'seq)
(require 'ob-tangle)

;; Mocking a built-in would otherwise native-compile a wrapper for it, which
;; fails on this OS (see MACOSX_DEPLOYMENT_TARGET in basic.org).
(setq native-comp-enable-subr-trampolines nil)

(defconst vs_test/config
  (expand-file-name "../../packages/emacs/emacs_config/basic.org"
                    (file-name-directory (or load-file-name buffer-file-name))))

(defun vs_test/tangle ()
  "Tangle a copy of basic.org and return the text of the result."
  (let* ((dir (make-temp-file "emacs-test-" t))
         (org (expand-file-name "basic.org" dir))
         (el (expand-file-name "basic.el" dir))
         (org-confirm-babel-evaluate nil))
    (unwind-protect
        (progn
          (with-temp-file org
            (insert-file-contents vs_test/config)
            (goto-char (point-min))
            ;; Fails here, before tangling, if the header ever changes.
            (re-search-forward
             "^#\\+PROPERTY: header-args :tangle \\(~/\\.emacs\\.el\\)$")
            (replace-match el t t nil 1)
            (goto-char (point-min))
            (when (re-search-forward "^[ \t]*#\\+begin_src.*:tangle" nil t)
              (error "A block has its own :tangle; tests could overwrite it")))
          (org-babel-tangle-file org)
          (with-temp-buffer
            (insert-file-contents el)
            (buffer-string)))
      (delete-directory dir t))))

(defvar vs_test/source (vs_test/tangle)
  "The tangled config, as a string.")

(defun vs_test/forms ()
  "Return every top-level form of the config.  Signal an error if unbalanced."
  (with-temp-buffer
    (insert vs_test/source)
    (emacs-lisp-mode)
    (goto-char (point-min))
    (let (forms)
      (while (progn (forward-comment (point-max)) (not (eobp)))
        (push (read (current-buffer)) forms))
      (nreverse forms))))

(defun vs_test/load (prefix)
  "Define the config's top-level functions and variables named PREFIX*."
  (let ((found (seq-filter
                (lambda (form)
                  (and (memq (car-safe form) '(defun defvar defconst))
                       (string-prefix-p prefix (symbol-name (cadr form)))))
                (vs_test/forms))))
    (unless found (error "Nothing named %s* in %s" prefix vs_test/config))
    (dolist (form found) (eval form t))))

(provide 'test-helper)
