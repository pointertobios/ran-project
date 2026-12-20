# ran-project 根 Makefile：subproject 声明分发到各程序目录；构建只在 build/ 中，install 安装到 .install/

include Makefile.common

subproject std: std
subproject rasm: rasm
subproject rld: rld
subproject texted: texted
subproject rmake: rmake
subproject metaverse: metaverse

.PHONY: all install test clean

all:
    $(RMAKE) std
    $(RMAKE) rasm
    $(RMAKE) rld
    $(RMAKE) texted
    $(RMAKE) rmake

install:
    $(RMAKE) std install
    $(RMAKE) rasm install
    $(RMAKE) rld install
    $(RMAKE) texted install
    $(RMAKE) rmake install

test: install
    $(RMAKE) rld test

clean:
    $(RMAKE) std clean
    $(RMAKE) rasm clean
    $(RMAKE) rld clean
    $(RMAKE) texted clean
    $(RMAKE) rmake clean
    $(RMAKE) metaverse clean
