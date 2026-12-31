;; -*- coding: utf-8; lexical-binding: t; -*-

;; open for debug error when you need.
;;(setq debug-on-error t)

;; A big contributor to startup times is garbage collection.  Up the gc
;; threshold temporarily while init files load, then restore a sane value
;; once startup finishes (see `my/restore-gc-threshold' below).
;;
;; NOTE: 以前这里注释说由 `gcmh' 包恢复，但 gcmh 从未安装/require，
;; 导致 `gc-cons-threshold' 一直是 `most-positive-fixnum'（等价于禁用自动 GC），
;; 长时间会话（如 LispM 持续流式输出）垃圾无限堆积，Emacs 涨到十几 GB 后被
;; 内核 OOM killer 杀掉。 不要删掉下面的恢复钩子。
(setq gc-cons-threshold most-positive-fixnum
      gc-cons-percentage 0.6)

(defun my/restore-gc-threshold ()
  "Restore a sane GC threshold after startup and collect garbage when idle.
With the threshold left at `most-positive-fixnum' automatic GC never runs,
so a long-running session grows until the OOM killer stops Emacs."
  (setq gc-cons-threshold (* 64 1024 1024)
        gc-cons-percentage 0.1)
  ;; Collect when idle if at least a quarter of the threshold was allocated
  ;; (same trick as lispm-desktop-early.el).
  (run-with-idle-timer 5 t #'garbage-collect-maybe 4))

(add-hook 'after-init-hook #'my/restore-gc-threshold)


(let ((dir (locate-user-emacs-file "lisp")))
  (add-to-list 'load-path (file-name-as-directory dir)))  

(setq custom-file (locate-user-emacs-file "custom.el"))
(load custom-file 'no-error 'no-message)  
 
(require 'init-package)
(require 'init-evil)
(require 'init-basic)
(require 'init-leader-key)
(require 'init-completion)
;;使用内置的 tab-bar 在 init-window 配置 
;(require 'init-awesome-tab)

(require 'init-search)
(require 'init-ui)
(require 'init-org)
(require 'init-text-manipulation)
(require 'init-window)
(require 'init-tabs)
(require 'init-dev)
(require 'init-git)
(require 'init-python)
(require 'init-haskell)
(require 'init-tools)
(require 'init-md)
(require 'init-lispm)

(provide 'init)

;;; init.el ends here
