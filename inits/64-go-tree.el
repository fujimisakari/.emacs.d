;;; 64-go-tree.el --- go-tree 連携設定 -*- lexical-binding: t; -*-

;;; Commentary:
;; 開いているバッファのファイルを go-tree に渡して実行し、結果を popwin で表示する。

;;; Code:

(require 'ansi-color)

(defvar my/go-tree-command "go-tree"
  "実行する go-tree コマンド名またはフルパス。")

(defvar my/go-tree-buffer-name "*go-tree*"
  "go-tree の実行結果を表示するバッファ名。popwin(16-popwin.el)でポップアップ表示する。")

(defun my/go-tree-current-file ()
  "現在のバッファのファイルパスを返す。ファイルを開いていなければエラー。"
  (let ((file (buffer-file-name)))
    (unless file
      (user-error "このバッファはファイルを開いていません"))
    (when (buffer-modified-p)
      (message "注意: バッファが未保存です。ディスク上のファイルが対象になります"))
    (expand-file-name file)))

;;;###autoload
(defun my/go-tree ()
  "開いているバッファのファイルを go-tree に渡して実行し、結果を popwin で表示する。"
  (interactive)
  (let* ((path (my/go-tree-current-file))
         ;; フルパスではなくファイル名だけを渡し、そのファイルのディレクトリで実行する
         (file (file-name-nondirectory path))
         (dir (file-name-directory path))
         (exe (or (executable-find my/go-tree-command)
                  (user-error "%s が exec-path に見つかりません" my/go-tree-command)))
         (buf (get-buffer-create my/go-tree-buffer-name))
         status)
    (with-current-buffer buf
      (let ((inhibit-read-only t)
            (default-directory dir))
        (fundamental-mode)
        (erase-buffer)
        (insert (format "$ %s %s\n\n" my/go-tree-command file))
        ;; 標準出力・標準エラーをまとめてバッファへ出す
        (setq status (call-process exe nil t nil file))
        (ansi-color-apply-on-region (point-min) (point-max))
        (unless (eq status 0)
          (insert (format "\n[go-tree が終了コード %s で終了しました]\n" status)))
        (goto-char (point-min))
        (view-mode 1)))                 ; 読み取り専用・q で閉じる
    (display-buffer buf)
    (unless (eq status 0)
      (message "go-tree が失敗しました (終了コード %s)" status))))

(provide '64-go-tree)
;;; 64-go-tree.el ends here
