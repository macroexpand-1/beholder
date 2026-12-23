;;;; check.lisp: every check, each in a fresh SBCL.
;;;;
;;;;   sbcl --non-interactive --load test/check.lisp
;;;;
;;;; CI and the pre-push hook (.githooks/pre-push) both run this file, so the
;;;; two run the same checks. It stops at the first failing check and exits 1;
;;;; it exits 0 when every check passes.
;;;;
;;;; Every check has a deadline. A check still running at its deadline is
;;;; killed and reported as timed out, so a hang fails the run instead of
;;;; stalling it.

(require :asdf)

(defpackage #:beholder-check
  (:use #:common-lisp))

(in-package #:beholder-check)

(defstruct check
  (name nil :read-only t)
  (arguments nil :read-only t)
  (deadline-seconds nil :read-only t))

(defparameter *root*
  (uiop:pathname-parent-directory-pathname
   (uiop:pathname-directory-pathname *load-truename*))
  "The repository root. Every check runs from here.")

;;; Checks

(defun eval-arguments (forms)
  "SBCL arguments that evaluate each of FORMS, a list of strings, in order"
  (loop for form in forms
        append (list "--eval" form)))

(defun system-arguments (&rest forms)
  "SBCL arguments that load this checkout's beholder.asd and beholder-tests.asd, then
evaluate FORMS"
  (eval-arguments
   (list* "(require :asdf)"
          "(asdf:load-asd (truename \"beholder.asd\"))"
          "(asdf:load-asd (truename \"beholder-tests.asd\"))"
          forms)))

(defun bare-load-check ()
  "Load beholder with no init file and nothing on the source registry, so a dependency
creeping into beholder.asd fails here."
  (make-check :name "load beholder with only SBCL"
              :arguments (list* "--no-userinit"
                                (eval-arguments
                                 (list "(require :asdf)"
                                       "(asdf:initialize-source-registry '(:source-registry :ignore-inherited-configuration))"
                                       "(asdf:load-asd (truename \"beholder.asd\"))"
                                       "(asdf:load-system \"beholder\")")))
              :deadline-seconds 600))

;; test-system operates on beholder, which is not strict, so strict-build checks each
;; file alone and an undefined function only prints. Operating on the strict system
;; itself catches those, and forcing it keeps a warm fasl from hiding one.
(defun strict-check ()
  (make-check :name "strict-build beholder and its tests"
              :arguments (system-arguments
                          "(asdf:load-system \"beholder-tests\" :force '(\"beholder-tests\" \"beholder-tests/strict\"))")
              :deadline-seconds 600))

(defun test-check (system-name)
  (make-check :name (format nil "test ~a" system-name)
              :arguments (system-arguments (format nil "(asdf:test-system ~s)" system-name))
              :deadline-seconds 600))

(defparameter *checks*
  (list (bare-load-check)
        (strict-check)
        (test-check "beholder"))
  "Every check, in the order they run, fast ones first.")

;;; Running

(defun sbcl-command (check)
  "The command line for CHECK, run by the same SBCL that loaded this file"
  (list* (namestring sb-ext:*runtime-pathname*)
         "--non-interactive"
         (check-arguments check)))

(defun seconds-since (start)
  "Whole seconds since START, in internal real time"
  (floor (- (get-internal-real-time) start) internal-time-units-per-second))

(defun wait-for-exit (process check)
  "Poll PROCESS, which runs CHECK, until it exits. Returns :exited, or :timed-out once
CHECK's deadline passes"
  (loop with start = (get-internal-real-time)
        unless (uiop:process-alive-p process)
          return :exited
        when (> (seconds-since start) (check-deadline-seconds check))
          return :timed-out
        do (sleep 1/10)))

(defun run-check (check)
  "Run CHECK in a fresh SBCL and kill it at its deadline. Returns :passed,
:failed or :timed-out"
  (format t "~&~%=== ~a ===~%" (check-name check))
  (finish-output)
  (let ((process (uiop:launch-program (sbcl-command check)
                                      :directory *root*
                                      :output :interactive
                                      :error-output :interactive)))
    (ecase (wait-for-exit process check)
      (:exited
       (if (zerop (uiop:wait-process process)) :passed :failed))
      (:timed-out
       (uiop:terminate-process process :urgent t)
       (uiop:wait-process process)
       :timed-out))))

(defun run-checks (checks)
  "Run CHECKS in order and stop at the first that does not pass. Returns
:passed, or :failed or :timed-out with that check as a second value."
  (dolist (check checks :passed)
    (let ((outcome (run-check check)))
      (unless (eq outcome :passed)
        (return (values outcome check))))))

(defun report-and-exit (outcome &optional check)
  (ecase outcome
    (:passed
     (format t "~&~%=== all ~d checks passed ===~%" (length *checks*))
     (uiop:quit 0))
    (:failed
     (format t "~&~%=== FAILED: ~a ===~%" (check-name check))
     (uiop:quit 1))
    (:timed-out
     (format t "~&~%=== TIMED OUT after ~ds: ~a ===~%"
             (check-deadline-seconds check) (check-name check))
     (uiop:quit 1))))

(multiple-value-call #'report-and-exit (run-checks *checks*))
