#!/bin/bash

echo "启动后端..."
cd /DATABASE-1/cowpea_api/
# 这里的 python 最好用 conda 环境的全路径，防止环境错乱
# 你可以用 `which python` 查看当前全路径，假设是下面这个：
nohup /home/naibin/miniconda3/envs/cowpea-api/bin/python -m uvicorn app.main:app --host 127.0.0.1 --port 8787 --reload > backend.log 2>&1 &

echo "启动前端..."
cd ~/naibin.bio-vue/
nohup npm run dev -- --host 0.0.0.0 > frontend.log 2>&1 &

echo "✅ 全部已提交到后台！"
