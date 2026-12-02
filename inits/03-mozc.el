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
