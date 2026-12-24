# libran 编译器前端库构建 Makefile

include ../../Makefile.common

LIBRAN_OBJS = $(BUILD_DIR)/ranlang/libran/src/error.obj $(BUILD_DIR)/ranlang/libran/src/ast/nodes.obj $(BUILD_DIR)/ranlang/libran/src/lexer/lexer.obj $(BUILD_DIR)/ranlang/libran/src/tree/tree.obj $(BUILD_DIR)/ranlang/libran/src/parser/parser.obj

LEXER_HDRS = src/lexer/comments.rasmh src/lexer/strings.rasmh src/lexer/numbers.rasmh
PARSER_HDRS = src/parser/function.rasmh src/parser/alias.rasmh src/parser/let.rasmh src/parser/type.rasmh src/parser/params.rasmh src/parser/body.rasmh src/parser/expr_ops.rasmh src/parser/expr.rasmh src/parser/messages.rasmh

.PHONY: libran libran-install libran-clean

libran: $(BUILD_DIR)/ranlang/libran/libran.ranlib

libran-install: libran
    cp $(BUILD_DIR)/ranlang/libran/libran.ranlib $(INSTALL_DIR)/libran.ranlib

libran-clean:
    rm -rf $(BUILD_DIR)/ranlang/libran

$(BUILD_DIR)/ranlang/libran/libran.ranlib: $(LIBRAN_OBJS)
    @mkdir -p $(BUILD_DIR)/ranlang/libran
    $(RLD) ranlib $@ $^

$(BUILD_DIR)/ranlang/libran/src/lexer/lexer.obj: src/lexer/lexer.rasm src/defs.rasmh $(LEXER_HDRS)
    @mkdir -p $(BUILD_DIR)/ranlang/libran/src/lexer
    $(RASM) --include-dir $(STD_INCLUDE_DIR) $< $@

$(BUILD_DIR)/ranlang/libran/src/parser/parser.obj: src/parser/parser.rasm src/defs.rasmh $(PARSER_HDRS)
    @mkdir -p $(BUILD_DIR)/ranlang/libran/src/parser
    $(RASM) --include-dir $(STD_INCLUDE_DIR) $< $@

$(BUILD_DIR)/ranlang/libran/src/%.obj: src/%.rasm src/defs.rasmh
    @mkdir -p $(BUILD_DIR)/ranlang/libran/src/ast $(BUILD_DIR)/ranlang/libran/src/lexer $(BUILD_DIR)/ranlang/libran/src/parser $(BUILD_DIR)/ranlang/libran/src/tree
    $(RASM) --include-dir $(STD_INCLUDE_DIR) $< $@
