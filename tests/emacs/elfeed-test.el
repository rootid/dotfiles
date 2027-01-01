;;; elfeed-test.el --- Tests for the feed list -*- lexical-binding: t -*-

(require 'test-helper)
(vs_test/load "vs_path/")
(vs_test/load "vs_elfeed/")

(ert-deftest elfeed/feed-categories ()
  "Level 2 headings under :elfeed:, without tags or ignored categories."
  (let ((vs_elfeed/feeds-file (make-temp-file "feeds-" nil ".org")))
    (unwind-protect
        (progn
          (with-temp-file vs_elfeed/feeds-file
            (insert "* Feeds :elfeed:\n** Engineering :eng:\n*** [[https://a.test][A]]\n"
                    "** AI / Research :ai:\n** Needs fixing :ignore:\n"
                    "* Notes\n** Not a category\n"))
          (should (equal (vs_elfeed/feed-categories)
                         '("Engineering" "AI / Research"))))
      (kill-buffer (find-buffer-visiting vs_elfeed/feeds-file))
      (delete-file vs_elfeed/feeds-file))))
