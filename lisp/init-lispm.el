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
    (add-hook 'lispm-session-mode-hook #'my/lispm-disable-visual-fill-column))

  ;;; One-cell glyphs for the symbols LispM pads its boxes with
  ;; LispM frames the welcome box and status lines with │ ─ ╭ ╮ and pads
  ;; each row by `string-width', which counts symbols like ✻ as one
  ;; column.  The default font here, Hack Nerd Font Mono, has no glyph
  ;; for ✻ (nor for ✢ ✳ ✶ ✽ ✓ ✗), so Emacs falls back to Unifont,
  ;; whose glyph is wider than one cell: the row overflows and the right
  ;; border of the welcome box no longer lines up.  Give just those
  ;; symbols a monospace font that draws them one cell wide.
  (defcustom my/lispm-symbol-font "DejaVu Sans Mono"
    "Monospace font used for LispM symbols the default font draws too wide.
Only symbols that the default font cannot draw at one cell width are
mapped to this font.  nil leaves the fontset alone."
    :type '(choice (string :tag "Font family") (const :tag "Leave alone" nil))
    :group 'lispm)

  (defconst my/lispm-one-cell-symbols "✢✳✶✻✽✓✗✦"
    "Symbols LispM uses in fixed-width fields but the default font lacks.")

  (defun my/lispm--fix-symbol-widths (&rest _)
    "Map LispM's box symbols to a one-cell font where the default font fails.
Does nothing unless a graphical frame is up and `my/lispm-symbol-font'
is installed.  Symbols the default font already draws one cell wide are
left alone, and running this again is harmless."
    (when (and my/lispm-symbol-font
               (display-graphic-p)
               (find-font (font-spec :family my/lispm-symbol-font)))
      (let ((cell (frame-char-width)))
        (dolist (ch (string-to-list my/lispm-one-cell-symbols))
          (when (> (string-pixel-width (string ch)) cell)
            (set-fontset-font t ch my/lispm-symbol-font))))))

  (my/lispm--fix-symbol-widths)
  (add-hook 'after-make-frame-functions #'my/lispm--fix-symbol-widths)

  ;;; Keep the conversation the main window when a stage pane opens.
  ;; LispM's own planner (`lispm-ui-stage-plan-initial-split', in
  ;; ~/.lispm/sys/lispm-ui/lispm-ui-stage.el) reserves at most 68 columns for
  ;; the conversation and hands all the rest to the stage, so on a wide frame
  ;; the stage ends up taking two thirds of the width.  Cap the stage at a
  ;; share of the frame, keep it on the right, and let the conversation keep
  ;; the remainder.
  (defcustom my/lispm-stage-width-ratio 0.4
    "Largest share of the frame width an agent stage pane may take.
The conversation window keeps the rest.  Stage panes always open on the
right (never below); narrow frames shrink the stage down to 20 columns
before giving up.  nil restores LispM's default planning."
    :type '(choice (number :tag "Ratio of frame width")
                   (const :tag "LispM default" nil))
    :group 'lispm)

  (defun my/lispm-stage--cap-initial-split (orig cur-w cur-h primary-min-w req-w req-h)
    "Plan the first stage split with ORIG, capped by `my/lispm-stage-width-ratio'.
CUR-W and CUR-H are the host window's size, PRIMARY-MIN-W the columns the
conversation needs, REQ-W and REQ-H the stage's minimum size.  Always splits
on the right, never below: the stage gets at most the ratio share (or what
the conversation can spare), and the conversation keeps the rest."
    (let* ((ratio my/lispm-stage-width-ratio)
           (avail (- cur-w primary-min-w 1))
           (wanted (and (numberp ratio) (floor (* cur-w ratio)))))
      (cond
       ((null wanted)
        (funcall orig cur-w cur-h primary-min-w req-w req-h))
       ((>= avail 20)
        (list :side 'right
              :size (- (max 20 (min (max req-w wanted) avail)))))
       (t
        (list :side 'right :size nil)))))

  (with-eval-after-load 'lispm-ui-stage
    (unless (advice-member-p #'my/lispm-stage--cap-initial-split
                             'lispm-ui-stage-plan-initial-split)
      (advice-add 'lispm-ui-stage-plan-initial-split :around
                  #'my/lispm-stage--cap-initial-split)))

  ;;; Popper popups while the LispM conversation is on screen
  ;; A bottom popup (Compile-Log, Help, Messages...) in a frame showing the
  ;; LispM conversation pushes the prompt/input area up and hides the
  ;; conversation output.  In such a frame, show popper popups as a
  ;; width-capped side window on the right instead; anywhere else popper
  ;; keeps its own bottom placement, untouched.
  (with-eval-after-load 'popper
    (defcustom my/lispm-popper-right-width-ratio 0.35
      "Largest share of the frame width a LispM popup window may take."
      :type 'number
      :group 'lispm)

    (defcustom my/lispm-popper-right-min-width 36
      "Minimum width in columns of a LispM popup window."
      :type 'integer
      :group 'lispm)

    (defcustom my/lispm-popper-right-max-width 72
      "Maximum width in columns of a LispM popup window."
      :type 'integer
      :group 'lispm)

    (defcustom my/lispm-popper-right-main-min-width 80
      "Columns kept for the main window when a LispM popup opens on wide frames."
      :type 'integer
      :group 'lispm)

    (defun my/lispm-popper--conversation-p ()
      "Non-nil when the selected frame shows a LispM conversation buffer."
      (seq-some (lambda (win)
                  (with-current-buffer (window-buffer win)
                    (or (derived-mode-p 'lispm-chat-mode)
                        (bound-and-true-p lispm-session-mode))))
                (window-list (selected-frame) 'no-minibuf)))

    (defun my/lispm-popper--fit-width (win)
      "Resize the right side window WIN to the capped popup width."
      (let* ((fw (frame-width (window-frame win)))
             (w (max my/lispm-popper-right-min-width
                     (min my/lispm-popper-right-max-width
                          (floor (* fw my/lispm-popper-right-width-ratio))
                          (max my/lispm-popper-right-min-width
                               (- fw my/lispm-popper-right-main-min-width))))))
        (ignore-errors
          (window-resize win (- w (window-total-width win)) t 'safe))))

    (defun my/lispm-popper-display-popup-at-right (buffer &optional alist)
      "Display popup BUFFER in a width-capped side window on the right."
      (let ((win (display-buffer-in-side-window
                  buffer
                  (append `((side . right)
                            (slot . 0)
                            (window-width . my/lispm-popper--fit-width)
                            (preserve-size . (t . nil)))
                          alist))))
        (when (window-live-p win)
          (my/lispm-popper--fit-width win)
          (select-window win))
        win))

    (defun my/lispm-popper-display-popup (buffer &optional alist)
      "Show popper BUFFER on the right in a LispM frame, at bottom otherwise."
      (if (my/lispm-popper--conversation-p)
          (my/lispm-popper-display-popup-at-right buffer alist)
        (popper-select-popup-at-bottom buffer alist)))

    (setq popper-display-function #'my/lispm-popper-display-popup)
    ;; `popper-mode' writes its `display-buffer-alist' entry when it starts,
    ;; using the value of `popper-display-function' at that time; update an
    ;; existing entry as well for when the mode is already on.
    (setq display-buffer-alist
          (mapcar (lambda (entry)
                    (if (and (consp entry)
                             (eq (car entry) 'popper-display-control-p))
                        '(popper-display-control-p (my/lispm-popper-display-popup))
                      entry))
                  display-buffer-alist))))

(provide 'init-lispm)
;;; init-lispm.el ends here
