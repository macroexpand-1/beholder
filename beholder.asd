;;;; beholder.asd

(defsystem "beholder"
  :description "Check a color palette, or have one found for you. Measures
contrast, colorfulness and how far apart colors look, and searches for the most
colorful set that meets your targets. No dependencies."
  :author "Real Limoges"
  :license "BSD-2-Clause"
  :serial t
  :components ((:module "src"
                :components ((:file "package")
                             (:file "color")
                             (:file "assess")
                             (:file "solve")
                             (:file "json")
                             (:file "main"))))
  :in-order-to ((test-op (test-op "beholder-tests"))))
