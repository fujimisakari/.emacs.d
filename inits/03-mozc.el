;;; 03-mozc.el --- mozc設定 -*- lexical-binding: t; -*-

(require 'mozc)
(setq default-input-method "japanese-mozc")
(setq mozc-helper-program-name "mozc_emacs_helper")

;; Changing the color of the cursor with on/off
(require 'mozc-cursor-color)
;; カーソルカラーを設定する
(setq mozc-cursor-color-alist
      '((direct . "Yellow2")
        (read-only . "LimeGreen")
        (hiragana . "DodgerBlue")
        (full-katakana . "goldenrod")
        (half-ascii . "dark orchid")
        (full-ascii . "orchid")
        (half-katakana . "dark goldenrod")))

(defun my/enable-key-chord-mode ()
  "Enable key-chord-mode."
  (key-chord-mode 1))
(add-hook 'input-method-deactivate-hook #'my/enable-key-chord-mode)

;; use postframe with mozc
(require 'mozc-posframe)
(mozc-posframe-register)
(setq mozc-candidate-style 'posframe)

;; 日本語入力時の候補メニューが表示されない問題の対応
;; https://w.atwiki.jp/ntemacs/pages/48.html
(defun my/mozc-protobuf-get-fix (orig-fun &rest args)
  "Fix mozc candidate window display issue."
  (when (eq (nth 1 args) 'candidate-window)
    (setf (nth 1 args) 'candidates))
  (apply orig-fun args))
(advice-add 'mozc-protobuf-get :around #'my/mozc-protobuf-get-fix)

;; 変換待ち(preedit)中のみ C-; / C-' で英数変換 (小文字→大文字→先頭大文字→小文字…)
;;   C-; : 半角英数 (Mozc の F10 相当)
;;   C-' : 全角英数 (Mozc の F9 相当)
;; キーバインドは 99-keybind.el で設定
;; mozc_emacs_helper は F9/F10 を連打しても大文字小文字を循環しないため、
;; 1回目だけ Mozc に任せ、2回目以降は Emacs 側で文字列を作って差し替える。
;; preedit が無いときは通常のキーバインド (C-; consult-line, C-' ivy など) にフォールバック
;; NOTE: C-l は bind-key* (C-l C-l) が override map で C-l をプレフィックスにするため使えない
(defvar my/mozc-cycle-state nil "0:小文字 1:大文字 2:先頭大文字。")
(defvar my/mozc-cycle-raw nil "循環中の元の半角文字列。")
(defvar my/mozc-cycle-start nil "差し替え済みテキストの開始 marker。")
(defvar my/mozc-cycle-text nil "差し替え済みテキスト。")

(defun my/mozc-to-halfwidth (str)
  (mapconcat (lambda (c) (string (if (<= #xFF01 c #xFF5E) (- c #xFEE0) c))) str ""))

(defun my/mozc-to-fullwidth (str)
  (mapconcat (lambda (c) (string (if (<= ?! c ?~) (+ c #xFEE0) c))) str ""))

(defun my/mozc-cycle-form (raw state full)
  (let ((s (pcase state
             (0 (downcase raw))
             (1 (upcase raw))
             (_ (concat (upcase (substring raw 0 1)) (downcase (substring raw 1)))))))
    (if full (my/mozc-to-fullwidth s) s)))

(defun my/mozc-preedit-string (output)
  "Mozc の OUTPUT から preedit 文字列を半角にして返す。"
  (my/mozc-to-halfwidth
   (mapconcat (lambda (seg) (or (mozc-protobuf-get seg 'value) ""))
              (mozc-protobuf-get (mozc-protobuf-get output 'preedit) 'segment)
              "")))

(defun my/mozc-alnum-cycle (key full)
  "KEY (f9/f10) で英数変換し、連続実行で大文字小文字を循環する。FULL なら全角。"
  (let ((again (memq last-command '(my/mozc-half-alnum-cycle my/mozc-full-alnum-cycle))))
    (cond
     ;; preedit 中
     (mozc-preedit-in-session-flag
      (let* ((raw (my/mozc-preedit-string (mozc-send-key-event key))))
        (if (and again (eq my/mozc-cycle-state 0) (equal raw my/mozc-cycle-raw)
                 (> (length raw) 0))
            ;; 2回目: preedit を破棄して大文字版を確定挿入
            (progn
              (mozc-handle-event 'escape)
              (my/mozc-cycle-replace raw 1 full nil))
          ;; 1回目: Mozc に任せる (小文字の半角/全角英数)
          (mozc-handle-event key)
          (setq my/mozc-cycle-state 0 my/mozc-cycle-raw raw))))
     ;; 差し替え済みテキストを更に循環
     ((and again my/mozc-cycle-state my/mozc-cycle-start
           (eq (marker-buffer my/mozc-cycle-start) (current-buffer))
           (let ((st (marker-position my/mozc-cycle-start)))
             (and (<= (+ st (length my/mozc-cycle-text)) (point-max))
                  (equal (buffer-substring-no-properties
                          st (+ st (length my/mozc-cycle-text)))
                         my/mozc-cycle-text))))
      (my/mozc-cycle-replace my/mozc-cycle-raw (mod (1+ my/mozc-cycle-state) 3)
                             full t))
     (t (mozc-fall-back-on-default-binding last-command-event)))))

(defun my/mozc-cycle-replace (raw state full replace)
  "RAW を STATE の形で挿入する。REPLACE が非nilなら前回挿入分を置き換える。"
  (let ((text (my/mozc-cycle-form raw state full))
        (start (if replace
                   (marker-position my/mozc-cycle-start)
                 (point))))
    (when replace
      (goto-char start)
      (delete-region start (+ start (length my/mozc-cycle-text))))
    (insert text)
    (setq my/mozc-cycle-state state
          my/mozc-cycle-raw raw
          my/mozc-cycle-text text
          my/mozc-cycle-start (copy-marker start))))

(defun my/mozc-half-alnum-cycle ()
  "preedit 中: 半角英数に変換し、連続実行で小文字/大文字/先頭大文字を循環する。"
  (interactive)
  (my/mozc-alnum-cycle 'f10 nil))

(defun my/mozc-full-alnum-cycle ()
  "preedit 中: 全角英数に変換し、連続実行で小文字/大文字/先頭大文字を循環する。"
  (interactive)
  (my/mozc-alnum-cycle 'f9 t))

;; Mac 固有の設定
;; https://www.inabamasaki.com/archives/1898
(when (eq system-type 'darwin)
  (defun my/eisuu-key ()
    "macOS の入力ソースを ABC (英数) に切り替える。"
    (interactive)
    (if (executable-find "macism")
        (call-process "macism" nil 0 nil "com.apple.keylayout.ABC")
      (call-process "osascript" nil 0 nil "-e"
                    "tell application \"System Events\" to key code 102")))
  ;; Mozc が起動されたら英数にする
  (add-hook 'mozc-mode-hook 'my/eisuu-key)
  ;; フレームがアクティブになった時英数にする
  (add-hook 'focus-in-hook 'my/eisuu-key))

;;; 03-mozc.el ends here
