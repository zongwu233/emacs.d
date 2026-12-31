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

  ;;; Token use and context size in the mode line
  ;; LispM puts only working agents in `global-mode-string' (λ[...]), which
  ;; doom-modeline shows as its `misc-info' segment, so a session's token use
  ;; and how full its context is were visible only through /cost, the
  ;; dashboard and `lispm-inspect'.  Add a readout for LispM buffers.
  ;;
  ;; LispM's backends carry no context window: `lispm-backends' has
  ;; :max-tokens, the output limit, only.  The window of a model is kept
  ;; here, by name; a model not listed shows its window as ? and leaves
  ;; `lispm-compact-threshold' alone.
  (defcustom my/lispm-model-context-windows
    '(("deepseek-v4.1-flash-1214" . 1000000)
      ("deepseek-v4.1-flash" . 1000000)
      ("deepseek-v4-flash-0731" . 1000000)
      ("deepseek-v4-pro" . 1000000))
    "Alist of (MODEL . TOKENS): context window of models LispM knows not of.
Used by `my/lispm--mode-line-tokens' to show how full the context is."
    :type '(alist :key-type string :value-type integer)
    :group 'lispm)

  (defcustom my/lispm-mode-line-tokens t
    "Non-nil shows a LispM buffer's token use and context size in the mode line."
    :type 'boolean
    :group 'lispm)

  (defun my/lispm--short-tokens (n)
    "Format token count N compactly: 950, 19k, 1.0M."
    (cond ((null n) "?")
          ((>= n 1000000) (format "%.1fM" (/ n 1000000.0)))
          ((>= n 10000) (format "%.0fk" (/ n 1000.0)))
          ((>= n 1000) (format "%.1fk" (/ n 1000.0)))
          (t (number-to-string n))))

  (defun my/lispm--mode-line-agent ()
    "The LispM agent of the current buffer, or nil."
    (when (or (derived-mode-p 'lispm-chat-mode)
              (bound-and-true-p lispm-session-mode))
      (let ((agent (or (bound-and-true-p lispm-chat-agent)
                       (bound-and-true-p lispm-session-agent))))
        (and (fboundp 'lispm-agent-p) (lispm-agent-p agent) agent))))

  (defun my/lispm--mode-line-tokens ()
    "Mode line segment: tokens used and context size of the LispM agent.
Shows the session's input and output tokens so far, and the size of its
context against the model's context window; the window is shown as ? when
`my/lispm-model-context-windows' does not know the model.  Turns red once
the context passes `lispm-compact-threshold'."
    (when my/lispm-mode-line-tokens
      (when-let* ((agent (my/lispm--mode-line-agent)))
        (let* ((usage (lispm-agent-usage agent))
               (in (nth 0 usage))
               (out (nth 1 usage))
               (cached (nth 2 usage))
               (context (max 0 (lispm--estimated-tokens agent)))
               (reported (lispm-agent-context agent))
               (model (ignore-errors (lispm-agent-model* agent)))
               (window (cdr (assoc model my/lispm-model-context-windows)))
               (threshold (bound-and-true-p lispm-compact-threshold))
               (idle (bound-and-true-p lispm-compact-idle))
               (full (and window (> window 0) (/ (* 100.0 context) window)))
               (face (if (and threshold
                              (> context (* (if (numberp idle) idle 1.0)
                                            threshold)))
                         'error
                       'shadow))
               (text (concat (format "%s↑ %s↓" (my/lispm--short-tokens in)
                                     (my/lispm--short-tokens out))
                             " · "
                             (format "ctx %s/%s" (my/lispm--short-tokens context)
                                     (if window (my/lispm--short-tokens window) "?")))))
          (propertize (concat " " text)
                      'face face
                      'help-echo (concat
                                  (format "LispM %s (%s)\n" (lispm-agent-name agent) (or model "?"))
                                  (format "tokens: %d in, %d out, %d from cache\n" in out cached)
                                  (if reported
                                      (format "last reported context: %d tokens\n" (car reported))
                                    "context not reported by a response yet\n")
                                  (format "context now: ~%d tokens (estimate)\n" context)
                                  (if window
                                      (format "model window: %d tokens, %.0f%% used\n" window (or full 0))
                                    (format "model window: unknown (add it to `my/lispm-model-context-windows')\n"))
                                  (when threshold
                                    (format "compaction threshold: %d tokens%s\n"
                                            threshold
                                            (if window
                                                (format " (%.0f%% of window)"
                                                        (* 100.0 (/ threshold (float window))))
                                              "")))))))))

  (defconst my/lispm--mode-line-tokens-entry
    '(:eval (my/lispm--mode-line-tokens))
    "Entry of `global-mode-string' showing LispM token use.")

  (unless (member my/lispm--mode-line-tokens-entry global-mode-string)
    (setq global-mode-string
          (append (ensure-list global-mode-string)
                  (list my/lispm--mode-line-tokens-entry))))

  ;;; Sum a session up at a share of its model's context window
  ;; LispM's own default, 120,000 tokens (`lispm-session-default-compact-threshold'),
  ;; suits a model whose window is a few hundred thousand; on one with a
  ;; million it hands the session over while most of the window is still
  ;; free.  Keep `lispm-compact-threshold' at this share of the window of
  ;; the model agents use, as far as `my/lispm-model-context-windows' knows
  ;; it; a model whose window is unknown leaves the threshold as it is.
  (defcustom my/lispm-compact-window-ratio 0.6
    "Share of a model's context window past which a session is summed up.
When the window of the model is known (see `my/lispm-model-context-windows'),
`lispm-compact-threshold' is kept at this fraction of it: 0.6 of a million
tokens comes to 600,000.  nil leaves `lispm-compact-threshold' alone."
    :type '(choice (number :tag "Share of the context window")
                   (const :tag "Leave the threshold alone" nil))
    :group 'lispm)

  (defun my/lispm--compact-threshold-for (model)
    "Threshold for MODEL at `my/lispm-compact-window-ratio' of its window, or nil.
nil when the ratio is off or `my/lispm-model-context-windows' does not
know MODEL."
    (when (numberp my/lispm-compact-window-ratio)
      (let ((window (cdr (assoc model my/lispm-model-context-windows))))
        (and (integerp window) (> window 0)
             (round (* window my/lispm-compact-window-ratio))))))

  (defun my/lispm--apply-compact-threshold (&optional agent)
    "Set `lispm-compact-threshold' to a share of its model's context window.
With AGENT, an agent whose model changed, use its model; otherwise the
model agents use by default.  A model whose window is unknown leaves the
threshold as it was."
    (when-let* ((model (if (and agent (fboundp 'lispm-agent-p) (lispm-agent-p agent))
                           (ignore-errors (lispm-agent-model* agent))
                         (ignore-errors
                           (or lispm-model
                               (plist-get (alist-get (lispm-backend-name) lispm-backends)
                                          :model))))))
      (when-let* ((threshold (my/lispm--compact-threshold-for model)))
        (unless (equal threshold lispm-compact-threshold)
          (setq lispm-compact-threshold threshold)
          (force-mode-line-update t)))))

  (defun my/lispm--watch-model (&rest _)
    "Recompute `lispm-compact-threshold' when the model or backends changed."
    (condition-case nil
        (my/lispm--apply-compact-threshold)
      (error nil)))

  (dolist (variable '(lispm-model lispm-backends
                      my/lispm-model-context-windows my/lispm-compact-window-ratio))
    (when (boundp variable)
      (add-variable-watcher variable #'my/lispm--watch-model)))

  (when (boundp 'lispm-model-change-functions)
    (add-hook 'lispm-model-change-functions #'my/lispm--apply-compact-threshold))

  (my/lispm--apply-compact-threshold)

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

  ;;; Trusted working directories outside an agent's root
  ;; LispM asks for approval on every write outside an agent's root directory
  ;; (`lispm-tools--in-root-p'), whatever the permission preset.  When the
  ;; user works on a project whose directory lies outside the root, the
  ;; approval prompt for the first outside write offers, as an extra answer,
  ;; to trust that whole directory from now on.  The answer is saved in
  ;; `custom-file' (`my/lispm-trusted-directories') and survives restarts, so
  ;; a new project asks once, never again.  Only the write / target check is
  ;; widened: `always-ask' tools and denied classes still ask or refuse.
  (defcustom my/lispm-trusted-directories nil
    "Directories agents may write to without approval, beyond their roots.
Each entry is an absolute directory name (with a trailing slash).  A file
inside one of them is treated as lying inside the agent's root by
`lispm-tools--in-root-p', so write tools run without asking.  The chat
approval prompt offers to add a directory here the first time an agent
writes outside its root."
    :type '(repeat directory)
    :group 'lispm)

  (defun my/lispm--broad-directory-p (dir)
    "Non-nil if DIR is too broad to trust as a whole (home, /, system dirs)."
    (let ((d (file-name-as-directory (file-truename (expand-file-name dir)))))
      (and (or (member d (list (file-name-as-directory (file-truename (expand-file-name "~/")))
                               "/" "/usr/" "/etc/" "/var/" "/opt/" "/bin/" "/sbin/"
                               "/lib/" "/lib64/" "/boot/" "/dev/" "/proc/" "/sys/"
                               "/home/" "/root/" "/mnt/" "/media/"))
               (string-prefix-p "/usr/" d)
               (string-prefix-p "/etc/" d))
           t)))

  (defun my/lispm--trusted-dir-p (file)
    "Non-nil when FILE (a truename) lies under one of `my/lispm-trusted-directories'."
    (seq-some (lambda (dir)
                (and (stringp dir)
                     (file-name-absolute-p dir)
                     (file-in-directory-p file dir)))
              my/lispm-trusted-directories))

  (defun my/lispm--in-root-or-trusted-p (orig agent file)
    "ORIG `lispm-tools--in-root-p' result, or non-nil when FILE is in a trusted directory."
    (or (funcall orig agent file)
        (let ((full (file-truename (expand-file-name file (lispm-principal-root agent)))))
          (my/lispm--trusted-dir-p full))))

  (defun my/lispm-trust-directory (dir)
    "Trust DIR and everything under it for writes without approval, for good.
Saves the answer in `custom-file'.  Returns the directory, or nil when DIR
is too broad to trust (see `my/lispm--broad-directory-p')."
    (let ((d (file-name-as-directory (file-truename (expand-file-name dir)))))
      (unless (my/lispm--broad-directory-p d)
        (unless (member d my/lispm-trusted-directories)
          (customize-save-variable 'my/lispm-trusted-directories
                                   (cons d my/lispm-trusted-directories)))
        d)))

  ;; --- The chat approval prompt offers trusting a new directory -------------

  (defcustom my/lispm-project-roots
    (list (expand-file-name "~/project/") (expand-file-name "~/projects/")
          (expand-file-name "~/src/") (expand-file-name "~/work/")
          (expand-file-name "~/code/") (expand-file-name "~/dev/"))
    "Directories holding one subdirectory per project.
For a file below one of them, the directory to offer trusting is that
project's own top-level subdirectory (e.g. ~/project/foo/), whatever
marker files happen to live higher up."
    :type '(repeat directory)
    :group 'lispm)

  (defun my/lispm--offer-directory-for (file)
    "Directory to offer trusting for FILE, as an absolute name with a trailing slash.
The top-level project directory below one of `my/lispm-project-roots'
when FILE is there; else the nearest ancestor of FILE holding a project
marker (`.git', `package.json', ...) that is not too broad to trust;
else the directory holding FILE."
    (let* ((dir (file-name-as-directory (file-truename (file-name-directory file))))
           (root (seq-find (lambda (r)
                             (file-in-directory-p dir (expand-file-name r)))
                           my/lispm-project-roots)))
      (if root
          ;; first path component below the project root, e.g. ~/project/foo/
          (let* ((base (file-name-as-directory (file-truename (expand-file-name root))))
                 (rel (file-relative-name dir base))
                 (top (car (split-string rel "/" t))))
            (if (and top (not (member top '("." ".."))))
                (expand-file-name (concat top "/") base)
              dir))
        (let ((marked nil)
              (d dir))
          ;; walk up, nearest marker wins
          (while (and (not marked)
                      (not (my/lispm--broad-directory-p d)))
            (when (seq-some (lambda (m) (file-exists-p (expand-file-name m d)))
                            '(".git" "package.json" "pyproject.toml" "Cargo.toml"
                              "go.mod" "CMakeLists.txt" "pom.xml" "build.gradle"))
              (setq marked d))
            (let ((parent (file-name-parent-directory d)))
              (if (or (null parent) (equal parent d)) (setq d nil) (setq d parent))))
          (or marked dir)))))

  (defun my/lispm--chat-trust-offer (&optional agent)
    "Directory AGENT's pending approval could be trusted whole, or nil.
Non-nil when the call awaits approval only because it writes files outside
AGENT's root, all targets lie in one trustable directory not yet trusted."
    (when-let* ((agent (or agent (bound-and-true-p lispm-chat-agent)))
                ((not (lispm-asked-condition agent)))
                (id (car (lispm-waiting-calls agent)))
                (call (gethash id (lispm-agent-pending agent)))
                (asked (lispm-asked call))
                (tool (plist-get asked :tool))
                (input (plist-get asked :input))
                ((consp input))
                ((eq (lispm-tool-call-permission tool input) 'write))
                (targets (lispm-tools--targets agent tool input))
                ((consp targets))
                (dirs (delete-dups
                       (mapcar (lambda (f)
                                 (my/lispm--offer-directory-for
                                  (expand-file-name f (lispm-principal-root agent))))
                               targets)))
                ((= (length dirs) 1))
                (dir (car dirs))
                ((not (my/lispm--broad-directory-p dir)))
                ((not (file-in-directory-p dir (lispm-principal-root agent))))
                ((not (my/lispm--trusted-dir-p dir)))
                ((lispm-tool-outside-write-p agent tool input)))
      dir))

  (defun my/lispm--chat-trust-label (dir)
    "The approval option offering to trust DIR for good."
    (format (lispm-tr "Yes, and always allow writes under %s (remembered)")
            (abbreviate-file-name dir)))

  (defun my/lispm--chat-options-around (orig options)
    "ORIG `lispm-chat--options', adding the trust option to a write approval prompt."
    (if (and (= (length options) 3)
             (equal (nth 0 options) (lispm-tr "Yes")))
        (if-let* ((dir (my/lispm--chat-trust-offer)))
            (funcall orig (append (seq-take options 2)
                                  (list (my/lispm--chat-trust-label dir))
                                  (last options)))
          (funcall orig options))
      (funcall orig options)))

  (defun my/lispm--chat-answers-around (orig)
    "ORIG `lispm-chat--answers', counting the trust option when offered."
    (let ((n (funcall orig)))
      (if (and (= n 3) (my/lispm--chat-trust-offer)) 4 n)))

  (defun my/lispm--chat-answer-around (orig n)
    "ORIG `lispm-chat-answer' for N, handling the trust option when offered.
Answer 3 trusts the directory and then answers \"Yes\"; the plain \"No\"
moves to answer 4."
    (if-let* (((not (lispm-chat-condition)))
              (dir (my/lispm--chat-trust-offer))
              ((memq n '(3 4))))
        (if (= n 3)
            (progn (my/lispm-trust-directory dir)
                   (funcall orig 1))
          (funcall orig 3))
      (funcall orig n)))

  (with-eval-after-load 'lispm-tool-permissions
    (unless (advice-member-p #'my/lispm--in-root-or-trusted-p
                             'lispm-tools--in-root-p)
      (advice-add 'lispm-tools--in-root-p :around
                  #'my/lispm--in-root-or-trusted-p)))

  (with-eval-after-load 'lispm-chat-view
    (unless (advice-member-p #'my/lispm--chat-options-around 'lispm-chat--options)
      (advice-add 'lispm-chat--options :around #'my/lispm--chat-options-around))
    (unless (advice-member-p #'my/lispm--chat-answers-around 'lispm-chat--answers)
      (advice-add 'lispm-chat--answers :around #'my/lispm--chat-answers-around))
    (unless (advice-member-p #'my/lispm--chat-answer-around 'lispm-chat-answer)
      (advice-add 'lispm-chat-answer :around #'my/lispm--chat-answer-around)))

(provide 'init-lispm)
;;; init-lispm.el ends here
