package ffi

import "runtime"

func GoroutinesImpl() int { return runtime.NumGoroutine() }
