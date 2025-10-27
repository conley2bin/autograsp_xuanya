# Docker 部署

## 构建
```bash
./build.sh          # 标准构建
./build.sh --proxy  # 使用代理构建（如果需要）
```

## 运行
```bash
./run.sh                    # 自动检测串口
./run.sh /dev/ttyUSB0      # 指定串口
```

## 要求
- Docker 20.10+
- 用户在 dialout 组（串口权限）：`sudo usermod -a -G dialout $USER`

## 问题
- **PyKDL错误**：已通过 `python3-pykdl` 包解决
- **串口未找到**：检查 USB 连接和权限