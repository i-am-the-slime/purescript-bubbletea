package ffi

import "runtime"

func GoroutinesImpl() int32 { return int32(runtime.NumGoroutine()) }
