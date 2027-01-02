;;; org-test.el --- Tests for vs_org -*- lexical-binding: t -*-

(require 'test-helper)
(require 'org)
(require 'org-clock)
(require 'org-id)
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

(defun vs_test/with-linked-org-env (body-fn)
  "Run BODY-FN inside a temporary Org environment with linked task sync enabled."
  (let* ((dir (make-temp-file "emacs-linked-test-" t))
         (inhibit-message t)
         (org-clock-into-drawer "CLOCKING")
         (org-clock-out-remove-zero-time-clocks nil)
         (org-clock-out-when-done t)
         (org-id-track-globally t)
         (org-id-locations-file (expand-file-name ".org-id-locations" dir))
         (org-id-locations (make-hash-table :test 'equal)))
    (unwind-protect
        (progn
          (vs_org/enable-linked-task-sync)
          (funcall body-fn dir))
      (when (and (fboundp 'org-clocking-p) (org-clocking-p))
        (org-clock-cancel))
      (vs_org/disable-linked-task-sync)
      (dolist (buffer (buffer-list))
        (when (string-prefix-p dir (or (buffer-file-name buffer) ""))
          (with-current-buffer buffer (set-buffer-modified-p nil))
          (kill-buffer buffer)))
      (delete-directory dir t))))

(defun vs_test/create-linked-pair (dir)
  "Create orig.org and daily.org in DIR and return (orig-buf . daily-buf)."
  (let* ((orig-file (expand-file-name "orig.org" dir))
         (daily-file (expand-file-name "daily.org" dir))
         (orig-buf (find-file-noselect orig-file))
         (daily-buf (find-file-noselect daily-file)))
    (with-current-buffer orig-buf
      (org-mode)
      (insert "* TODO Ship feature\n"
              ":PROPERTIES:\n"
              ":ID:       id-ship-1\n"
              ":END:\n"
              "* Design Note\n"
              ":PROPERTIES:\n"
              ":ID:       note-plain\n"
              ":END:\n")
      (save-buffer)
      (org-id-add-location "id-ship-1" orig-file)
      (org-id-add-location "note-plain" orig-file))
    (with-current-buffer daily-buf
      (org-mode)
      (insert "* Today\n"
              "** TODO [[id:id-ship-1][Ship feature]]\n"
              "** TODO Read [[id:note-plain][Design Note]]\n")
      (save-buffer))
    (cons orig-buf daily-buf)))

(ert-deftest org/linked-task-clock-in-and-out ()
  "Clocking in and out on a proxy heading records the clock in the original file and saves it."
  (vs_test/with-linked-org-env
   (lambda (dir)
     (pcase-let* ((`(,orig-buf . ,daily-buf) (vs_test/create-linked-pair dir)))
       (with-current-buffer daily-buf
         (goto-char (point-min))
         (search-forward "Ship feature")
         (org-clock-in)
         (should (eq (org-clocking-buffer) orig-buf))
         (org-clock-out))
       (should-not (org-clocking-p))
       (should-not (buffer-modified-p orig-buf))
       (with-current-buffer orig-buf
         (let ((text (buffer-string)))
           (should (string-match-p ":CLOCKING:\nCLOCK: .* => " text))))
       (with-current-buffer daily-buf
         (should-not (string-match-p ":CLOCKING:" (buffer-string))))))))

(ert-deftest org/linked-task-done-stops-clock-and-updates-original ()
  "Marking a clocked proxy heading DONE stops the clock and marks the original DONE."
  (vs_test/with-linked-org-env
   (lambda (dir)
     (pcase-let* ((`(,orig-buf . ,daily-buf) (vs_test/create-linked-pair dir))
                  (org-log-done 'note))
       (with-current-buffer daily-buf
         (goto-char (point-min))
         (search-forward "Ship feature")
         (org-clock-in)
         (should (eq (org-clocking-buffer) orig-buf))
         ;; Exercise background sync while outer org-log-done is 'note (non-interactive on proxy)
         (let ((org-log-done 'time))
           (org-todo "DONE"))
         (goto-char (point-min))
         (search-forward "Ship feature")
         (should (equal (org-get-todo-state) "DONE")))
       (should-not (org-clocking-p))
       (should-not (buffer-modified-p orig-buf))
       (with-current-buffer orig-buf
         (goto-char (point-min))
         (search-forward "Ship feature")
         (should (equal (org-get-todo-state) "DONE"))
         (should (string-match-p ":CLOCKING:\nCLOCK: .* => " (buffer-string))))))))

(ert-deftest org/linked-task-clock-out-state-switch-syncs-proxy ()
  "When org-clock-out switches the target state, the proxy heading updates too."
  (vs_test/with-linked-org-env
   (lambda (dir)
     (pcase-let* ((`(,orig-buf . ,daily-buf) (vs_test/create-linked-pair dir)))
       (with-current-buffer daily-buf
         (goto-char (point-min))
         (search-forward "Ship feature")
         (org-clock-in)
         (let ((org-clock-out-switch-to-state "DONE")
               (org-log-done 'time))
           (org-clock-out))
         (goto-char (point-min))
         (search-forward "Ship feature")
         (should (equal (org-get-todo-state) "DONE")))
       (should-not (org-clocking-p))
       (should-not (buffer-modified-p orig-buf))
       (with-current-buffer orig-buf
         (goto-char (point-min))
         (search-forward "Ship feature")
         (should (equal (org-get-todo-state) "DONE")))))))

(ert-deftest org/unlinked-task-and-plain-note-link-clock-locally ()
  "Unlinked TODOs and headings linking to plain non-TODO notes clock locally."
  (vs_test/with-linked-org-env
   (lambda (dir)
     (pcase-let* ((`(,orig-buf . ,daily-buf) (vs_test/create-linked-pair dir))
                  (standalone-file (expand-file-name "standalone.org" dir))
                  (standalone-buf (find-file-noselect standalone-file)))
       (with-current-buffer standalone-buf
         (org-mode)
         (insert "* TODO Standalone task\n")
         (save-buffer)
         (goto-char (point-min))
         (org-clock-in)
         (should (eq (org-clocking-buffer) standalone-buf))
         (org-clock-out)
         (let ((org-log-done 'time))
           (org-todo "DONE"))
         (should (equal (org-get-todo-state) "DONE"))
         (should (string-match-p ":CLOCKING:\nCLOCK: .* => " (buffer-string))))
       (with-current-buffer daily-buf
         (goto-char (point-min))
         (search-forward "Design Note")
         (org-clock-in)
         (should (eq (org-clocking-buffer) daily-buf))
         (org-clock-out)
         (let ((org-log-done 'time))
           (org-todo "DONE"))
         (should (equal (org-get-todo-state) "DONE"))
         (should (string-match-p ":CLOCKING:\nCLOCK: .* => " (buffer-string))))
       (with-current-buffer orig-buf
         (goto-char (point-min))
         (search-forward "Design Note")
         (should-not (org-get-todo-state))
         (should-not (string-match-p ":CLOCKING:" (buffer-string))))))))
