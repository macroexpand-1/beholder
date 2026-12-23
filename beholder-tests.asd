;;;; beholder-tests.asd: the tests, strict-built, apart from beholder.asd so beholder needs only SBCL

(defsystem "beholder-tests"
  :defsystem-depends-on ("strict-build")
  :class "strict-build:strict-system"
  :default-component-class "strict-build:strict-source-file"
  :description "Tests for beholder. Run them with (asdf:test-system \"beholder\")."
  :license "BSD-2-Clause"
  :depends-on ("beholder-tests/strict" "fiveam")
  :serial t
  :components ((:module "test"
                :components ((:file "package")
                             (:file "color")
                             (:file "assess")
                             (:file "solve")
                             (:file "json")
                             ;; run as a script by the pre-push hook and CI, never compiled
                             (:static-file "check.lisp"))))
  :perform (test-op (o c)
             (declare (ignore o c))
             (unless (uiop:symbol-call :fiveam :run!
                                       (uiop:find-symbol* :beholder-tests :beholder-tests))
               (error "beholder tests failed"))))

;; Sharing beholder's fasls would let this system find them up to date, after
;; beholder compiled them without strict-build, and skip the compile it exists for.
(defclass separate-fasl-file (strict-build:strict-source-file) ()
  (:documentation "A strict source file compiled to its own fasl, under strict/"))

(defmethod asdf:output-files ((compile-op asdf:compile-op) (file separate-fasl-file))
  (mapcar (lambda (fasl)
            (merge-pathnames (make-pathname :directory '(:relative "strict")) fasl))
          (call-next-method)))

(defsystem "beholder-tests/strict"
  :defsystem-depends-on ("strict-build")
  :class "strict-build:strict-system"
  :default-component-class separate-fasl-file
  :description "beholder's own sources, strict-built, so a warning in them fails the tests"
  :license "BSD-2-Clause"
  :serial t
  :components ((:module "src"
                :components ((:file "package")
                             (:file "color")
                             (:file "assess")
                             (:file "solve")
                             (:file "json")
                             (:file "main")))))

(defun source-file-names (system-name)
  (mapcar #'asdf:component-name
          (asdf:component-children (asdf:find-component system-name "src"))))

(unless (equal (source-file-names "beholder") (source-file-names "beholder-tests/strict"))
  (error "beholder-tests/strict must list the same src/ files as beholder, in the same order"))
