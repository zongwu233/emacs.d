;;; init-md.el  -*- lexical-binding: t -*-

;; Pixel alignment for org/markdown tables
;; NOTE: elpa 里装的是 GNU-devel 快照 (3.1.1.0.20261129)，不是 stable 3.1.1 (2024-03)。
;; stable 版的展开重对齐 advice 挂在 org-flag-region/outline-flag-region 上，
;; org 9.6+ 折叠走 org-fold-core，不再调用它们 -> #+STARTUP: overview 的文件
;; TAB 展开后表格不对齐。快照新增 valign--org-cycle-refontify (org-cycle-hook) 修复此问题。
;; 若日后 stable 发新版（>3.1.1），可换回 :ensure t 的常规安装。
(use-package valign
  :ensure t
  :hook ((markdown-mode org-mode) . valign-mode)
  :custom
  ;; 打开文件时自动重新对齐所有 org 表格（对齐结果不保存到文件，需每次打开时重排）
  (org-startup-align-all-tables t))

;; The markdown mode 
(use-package markdown-mode
  :ensure t
  :mode ("README\\(?:\\.md\\)?\\'" . gfm-mode)
  :hook (markdown-mode . visual-line-mode)
  :config
  :custom
  (markdown-header-scaling t)
  (markdown-enable-wiki-links t)
  (markdown-italic-underscore t)
  (markdown-asymmetric-header t)
  (markdown-gfm-uppercase-checkbox t)
  (markdown-enable-prefix-prompts nil)
  (markdown-fontify-code-blocks-natively t))

;; ReStructuredText
(use-package rst
  :ensure nil
  :hook ((rst-mode . visual-line-mode)
         (rst-adjust . rst-toc-update)))


(with-eval-after-load 'markdown-mode
  ;; ===============================
  ;; Headings: inherit org levels
  ;; ===============================
  (dolist (pair '((markdown-header-face-1 . org-level-1)
                  (markdown-header-face-2 . org-level-2)
                  (markdown-header-face-3 . org-level-3)
                  (markdown-header-face-4 . org-level-4)
                  (markdown-header-face-5 . org-level-5)
                  (markdown-header-face-6 . org-level-6)))
    (set-face-attribute (car pair) nil
                        :inherit (cdr pair)
                        :height 1.0
                        :weight 'bold))

  ;; ===============================
  ;; Lists
  ;; ===============================
  (when (facep 'markdown-list-face)
    (set-face-attribute 'markdown-list-face nil
                        :inherit 'org-list-dt
                        :weight 'normal))

  ;; ===============================
  ;; Code: inline & block
  ;; ===============================
  (when (facep 'markdown-inline-code-face)
    (set-face-attribute 'markdown-inline-code-face nil
                        :inherit 'org-code))

 (with-eval-after-load 'markdown-mode
  (setq markdown-fontify-code-blocks-natively nil
        markdown-enable-math nil
        markdown-fontify-whole-buffer nil))

  ;; ===============================
  ;; Quote
  ;; ===============================
  (when (facep 'markdown-blockquote-face)
    (set-face-attribute 'markdown-blockquote-face nil
                        :inherit 'org-quote))

  ;; ===============================
  ;; Links & emphasis
  ;; ===============================
  (when (facep 'markdown-link-face)
    (set-face-attribute 'markdown-link-face nil
                        :inherit 'org-link))

  (when (facep 'markdown-bold-face)
    (set-face-attribute 'markdown-bold-face nil
                        :weight 'bold))

  (when (facep 'markdown-italic-face)
    (set-face-attribute 'markdown-italic-face nil
                        :slant 'italic)))



(provide 'init-md)
