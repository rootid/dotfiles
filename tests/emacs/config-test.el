;;; config-test.el --- Checks on the tangled config -*- lexical-binding: t -*-

(require 'test-helper)

(ert-deftest config/parses ()
  "Every block reads cleanly, with no unbalanced parentheses."
  (should (> (length (vs_test/forms)) 50)))

(ert-deftest config/uses-lexical-binding ()
  "The cookie only works on the first line, so no block may precede it."
  (should (string-match-p "\\`.*-\\*- lexical-binding: t -\\*-" vs_test/source)))

(ert-deftest config/no-duplicate-functions ()
  "A second defun of the same name would silently replace the first."
  (let ((names (mapcar #'cadr (seq-filter (lambda (form) (eq (car-safe form) 'defun))
                                          (vs_test/forms)))))
    (should (equal names (seq-uniq names)))))
