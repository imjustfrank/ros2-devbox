SHELL := /usr/bin/env bash

.DEFAULT_GOAL := help

.PHONY: help install image image-all open test test-quick doctor

help:
	@echo "ros2-devbox 统一入口命令："
	@echo "  make install      一键部署 rosbox CLI 与宿主机 VSCode 桥梁插件"
	@echo "  make image        增量构建开发镜像（底座缺失时自动构建 base）"
	@echo "  make image-all    全量构建 base + develop 镜像"
	@echo "  make open [DIR]   以 DevContainer 模式在 VSCode 中打开目录（默认 src/example_cpp）"
	@echo "  make test         运行本地全链路自测"
	@echo "  make test-quick   仅运行静态校验 + 容器工具链冒烟测试"
	@echo "  make doctor       体检宿主机 Docker / VSCode / 镜像状态"

install:
	@./scripts/install.sh

image:
	@./scripts/build_image.sh

image-all:
	@./scripts/build_image.sh --all

open:
	@./bin/rosbox open $(DIR)

test:
	@./scripts/test.sh

test-quick:
	@./scripts/test.sh --quick

doctor:
	@./bin/rosbox doctor
