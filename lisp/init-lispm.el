;;; init-lispm.el --- LispM integration -*- lexical-binding: t; -*-

;; LispM Agent (standalone; no LispM Desktop)
;; Reuses the LispM components, prebuilt kernel, and packages under ~/.lispm.
;; Model/backend settings, credentials, and machine-specific paths live in
;; ~/.config/emacs/lispm-local.el, outside this repository.
;;
;; On machines without a LispM installation (for example a native Windows
;; Emacs), this file does nothing.

(defconst my/lispm-root-directory (expand-file-name "~/.lispm"))

(when (file-exists-p
       (expand-file-name "sys/lispm-agent/lisp/lispm-agent.el"
                         my/lispm-root-directory))
  (let* ((lispm-root my/lispm-root-directory)
         (components (list (expand-file-name "sys/lispm-ui" lispm-root)
                           (expand-file-name "sys/lispm-kernel/lisp" lispm-root)
                           (expand-file-name "sys/lispm-auth" lispm-root)
                           (expand-file-name "sys/lispm-agent/lisp" lispm-root)
                           (expand-file-name "sys/lispm-browser/lisp" lispm-root)))
         (components-root (expand-file-name "user/lispm-desktop-components" lispm-root))
         (auth-dirs (when (file-directory-p components-root)
                      (directory-files components-root t "\\`lispm-auth-[^.]" t))))
    (when auth-dirs
      (push (car (sort auth-dirs #'string>)) components))
    (dolist (dir components)
      (when (file-directory-p dir)
        (add-to-list 'load-path dir))))

  ;; Keep LispM Auth's encrypted store outside this repository.
  (setq lispm-auth-directory (expand-file-name "~/.config/emacs/lispm-auth/"))

  ;; Private, machine-local configuration (paths and model backends).
  ;; Loaded before `lispm-agent' so `lispm-directory' is in place when it
  ;; loads roles and characters.
  (let ((local (expand-file-name "~/.config/emacs/lispm-local.el")))
    (when (file-readable-p local)
      (load local nil t)))

  (require 'lispm-agent)

  (require 'lispm-kernel-desktop)
  (require 'lispm-kernel-exec)
  (lispm-kernel-sessions-mode 1)
  (lispm-kernel-exec-mode 1)

  (when (fboundp 'lispm-mode-line-mode)
    (lispm-mode-line-mode 1))

  ;;; LispM Browser (standalone; does not need LispM Desktop)
  ;; Requires an Emacs built with xwidgets on a graphical display (WebKitGTK
  ;; here).  Under WSLg there is no GPU compositing; without these variables
  ;; WebKitGTK shows a blank page or never runs page scripts.
  (when (and (display-graphic-p)
             (fboundp 'xwidget-webkit-new-session))
    (when (or (getenv "WSL_DISTRO_NAME")
              (getenv "WSL_INTEROP")
              (file-directory-p "/mnt/wslg"))
      (setenv "WEBKIT_DISABLE_DMABUF_RENDERER" "1")
      (setenv "WEBKIT_DISABLE_COMPOSITING_MODE" "1"))

    (require 'lispm-browser)
    (lispm-browser-setup)

    ;; Browser pages take their own keys (i, f, TAB, ...); Evil's normal state
    ;; would otherwise shadow them with Vim commands.
    (when (fboundp 'evil-set-initial-state)
      (evil-set-initial-state 'xwidget-webkit-mode 'emacs)))

  ;;; LispM Conversation | Transcript | Office tab keys
  ;; Conversation already has C-c C-t (transcript) and C-c C-o (office);
  ;; Office has C-c C-o (conversation) and t (transcript).  Add the missing
  ;; transcript-side keys so all three views can be reached without the mouse.
  (with-eval-after-load 'lispm-session
    (when (boundp 'lispm-session-mode-map)
      (keymap-set lispm-session-mode-map "C-c C-t" #'lispm-office--switch-to-conversation)
      (keymap-set lispm-session-mode-map "C-c C-o" #'lispm-office-switch)
      (keymap-set lispm-session-mode-map "C-c O" #'lispm-office-switch)))

  ;;; Keep LispM chat/session buffers free of visual-fill-column (see init-ui.el).
  (defun my/lispm-disable-visual-fill-column ()
    "Disable `visual-fill-column-mode' in the current LispM buffer."
    (when (or (derived-mode-p 'lispm-chat-mode)
              (bound-and-true-p lispm-session-mode))
      (visual-fill-column-mode -1)
      (setq-local visual-line-mode-hook
                  (remove #'visual-fill-column-mode visual-line-mode-hook))))

  (with-eval-after-load 'lispm-chat
    (add-hook 'lispm-chat-mode-hook #'my/lispm-disable-visual-fill-column))

  (with-eval-after-load 'lispm-session
    (add-hook 'lispm-session-mode-hook #'my/lispm-disable-visual-fill-column)))

(provide 'init-lispm)
;;; init-lispm.el ends here
