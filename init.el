;; -*- coding: utf-8; lexical-binding: t; -*-

;; open for debug error when you need.
;;(setq debug-on-error t)

;; GC 阈值策略（启动期提高阈值、`after-init-hook' 后恢复并空闲 GC）在
;; early-init.el 中设置。


(let ((dir (locate-user-emacs-file "lisp")))
  (add-to-list 'load-path (file-name-as-directory dir)))  
;; site-lisp/ 下的每个子目录都是独立小仓库（例如 init-lispm），自动加入 load-path
(let ((site-lisp (locate-user-emacs-file "site-lisp")))
  (when (file-directory-p site-lisp)
    (dolist (dir (directory-files site-lisp t "\\`[^.]"))
      (when (file-directory-p dir)
        (add-to-list 'load-path dir)))))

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
