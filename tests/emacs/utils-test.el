;;; utils-test.el --- Tests for vs_utils and vs_emacs -*- lexical-binding: t -*-

(require 'test-helper)
(vs_test/load "vs_utils/")
(vs_test/load "vs_emacs/")

(ert-deftest utils/collapse-blank-lines ()
  (with-temp-buffer
    (insert "a\n\n\n \t\nb\n\nc\nd\n")
    (vs_utils/collapse_blank_lines (point-min) (point-max))
    (should (equal (buffer-string) "a\n\nb\n\nc\nd\n"))))

(ert-deftest utils/collapse-blank-lines-only-in-region ()
  (with-temp-buffer
    (insert "a\n\n\nb\n")
    (let ((end (point)))
      (insert "c\n\n\nd\n")
      (vs_utils/collapse_blank_lines (point-min) end))
    (should (equal (buffer-string) "a\n\nb\nc\n\n\nd\n"))))

(defun utils-test/quit-with (parent)
  "Quit from a client frame beside one whose parent is PARENT.
Return `emacs' if Emacs would quit, or `frame' if only the frame would."
  (cl-letf (((symbol-function 'frame-parameter) (lambda (&rest _) 'nowait))
            ((symbol-function 'selected-frame) (lambda () 'main))
            ((symbol-function 'frame-list) (lambda () '(main other)))
            ((symbol-function 'frame-parent) (lambda (&rest _) parent))
            ((symbol-function 'save-buffers-kill-emacs) (lambda (&rest _) 'emacs)))
    (vs_emacs/quit-ignoring-child-frames (lambda (&rest _) 'frame))))

(ert-deftest utils/quit-ignores-child-frames ()
  (should (eq (utils-test/quit-with 'main) 'emacs))
  (should (eq (utils-test/quit-with nil) 'frame)))
