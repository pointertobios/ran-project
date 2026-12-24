# ranlang 语言子项目入口 Makefile：引入 libran 前端库与 ranc 编译器构建规则

include ../Makefile.common
include libran/Makefile
include ranc/Makefile

.PHONY: all install test clean

all: libran ranc

install: ranc-install

test: ranc-test

clean: libran-clean ranc-clean
