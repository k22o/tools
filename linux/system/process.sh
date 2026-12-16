### プロセスの確認
ps aux # プロセスの表示
pstree # process tree

### ジョブ制御
sleep 5 & # background実行
fg # background実行をforegroundに
^Z # foreground実行を中断
bg # 中断したものをbackgroundで再実行

### シグナル
kill <PID> # 終了 (kill -s TERM <PID> と同じ。強制終了は kill -9 <PID>)
kill -l # シグナル一覧
