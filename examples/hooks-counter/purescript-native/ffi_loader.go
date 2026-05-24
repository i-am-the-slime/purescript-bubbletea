package ffi_loader

// Blank-import the FFI for every PS module Main depends on. The init() in each
// of these packages registers itself with the purescript-native runtime.
import (
	_ "github.com/i-am-the-slime/go-ffi/purescript-aff"
	_ "github.com/i-am-the-slime/go-ffi/purescript-arrays"
	_ "github.com/i-am-the-slime/go-ffi/purescript-effect"
	_ "github.com/i-am-the-slime/go-ffi/purescript-foldable-traversable"
	_ "github.com/i-am-the-slime/go-ffi/purescript-functions"
	_ "github.com/i-am-the-slime/go-ffi/purescript-partial"
	_ "github.com/i-am-the-slime/go-ffi/purescript-prelude"
	_ "github.com/i-am-the-slime/go-ffi/purescript-st"
	_ "github.com/i-am-the-slime/go-ffi/purescript-tuples"
	_ "github.com/i-am-the-slime/go-ffi/purescript-strings"
	_ "github.com/i-am-the-slime/go-ffi/purescript-unfoldable"
	_ "github.com/i-am-the-slime/go-ffi/purescript-unsafe-coerce"
	_ "github.com/i-am-the-slime/purescript-bubbletea/ffi"
)
