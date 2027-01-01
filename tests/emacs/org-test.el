;;; org-test.el --- Tests for vs_org -*- lexical-binding: t -*-

(require 'test-helper)
(vs_test/load "vs_org/")

(defun vs_test/archive-cancelled (text &optional region-end)
  "Return TEXT after archiving its cancelled tasks.
With REGION-END, a string, select from the first task up to it first."
  (let* ((dir (make-temp-file "emacs-test-" t))
         (file (expand-file-name "tasks.org" dir))
         (transient-mark-mode t)
         (inhibit-message t)
         (header "#+TODO: TODO | DONE CANCELLED\n"))
    (unwind-protect
        (progn
          (with-temp-file file (insert header text))
          (with-current-buffer (find-file-noselect file)
            (goto-char (+ (point-min) (length header)))
            (when region-end
              (push-mark (point) t t)
              (search-forward region-end)
              (beginning-of-line))
            (vs_org/archive_cancelled_tasks)
            (buffer-substring-no-properties
             (+ (point-min) (length header)) (point-max))))
      (dolist (buffer (buffer-list))
        (when (string-prefix-p dir (or (buffer-file-name buffer) ""))
          (with-current-buffer buffer (set-buffer-modified-p nil))
          (kill-buffer buffer)))
      (delete-directory dir t))))

(ert-deftest org/archive-cancelled-adjacent ()
  "Archiving a task must not skip the one right after it."
  (should (equal (vs_test/archive-cancelled
                  "* CANCELLED a\n* CANCELLED b\n* CANCELLED c\n* TODO d\n* CANCELLED e\n")
                 "* TODO d\n")))

(ert-deftest org/archive-cancelled-nested ()
  "Subtasks are checked too, and go along with a cancelled parent."
  (should (equal (vs_test/archive-cancelled
                  "* TODO a\n** CANCELLED b\n** CANCELLED c\n* CANCELLED d\n** TODO e\n* TODO f\n")
                 "* TODO a\n* TODO f\n")))

(ert-deftest org/archive-cancelled-only-in-region ()
  "With a region, keep its other tasks and everything outside it."
  (should (equal (vs_test/archive-cancelled
                  "* TODO a\n* CANCELLED b\n* CANCELLED c\n* TODO d\n* TODO end\n* CANCELLED f\n"
                  "* TODO end")
                 "* TODO a\n* TODO d\n* TODO end\n* CANCELLED f\n")))
