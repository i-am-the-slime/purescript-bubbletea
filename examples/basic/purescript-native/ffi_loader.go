package ffi_loader

import (
	"fmt"
	tea "github.com/charmbracelet/bubbletea"
	. "github.com/purescript-native/go-runtime"
	_ "project.localhost/ffi"
)

// Minimal FFI loader for basic example
func init() {
	// Basic Effect FFI implementations
	effectExports := Foreign("Effect")
	effectExports["bindE"] = func(a Any) Any {
		return func(f Any) Any {
			return func() Any {
				result := a.(func() Any)()
				return f.(func(Any) Any)(result).(func() Any)()
			}
		}
	}
	effectExports["pureE"] = func(a Any) Any {
		return func() Any { return a }
	}
	
	// Basic Console FFI implementations  
	consoleExports := Foreign("Effect.Console")
	consoleExports["log"] = func(s Any) Any {
		return func() Any {
			println(s.(string))
			return nil
		}
	}
	
	// Effect.Uncurried FFI implementations
	uncurriedExports := Foreign("Effect.Uncurried")
	uncurriedExports["runEffectFn1"] = func(f Any) Any {
		return func(a Any) Any {
			return func() Any {
				return f.(func(Any) Any)(a)
			}
		}
	}
	uncurriedExports["runEffectFn4"] = func(f Any) Any {
		return func(a Any) Any {
			return func(b Any) Any {
				return func(c Any) Any {
					return func(d Any) Any {
						return func() Any {
							return f.(func(Any, Any, Any, Any) Any)(a, b, c, d)
						}
					}
				}
			}
		}
	}
	
	// Data.Semigroup FFI implementations
	semigroupExports := Foreign("Data.Semigroup")
	semigroupExports["concatString"] = func(a Any) Any {
		return func(b Any) Any {
			return a.(string) + b.(string)
		}
	}
	
	// Data.Show FFI implementations
	showExports := Foreign("Data.Show")
	showExports["showIntImpl"] = func(n Any) Any {
		return fmt.Sprintf("%d", n.(int))
	}
	
	// Data.Semiring FFI implementations  
	semiringExports := Foreign("Data.Semiring")
	semiringExports["intAdd"] = func(a Any) Any {
		return func(b Any) Any {
			return a.(int) + b.(int)
		}
	}
	semiringExports["intMul"] = func(a Any) Any {
		return func(b Any) Any {
			return a.(int) * b.(int)
		}
	}
	
	// Data.Ord FFI implementations
	ordExports := Foreign("Data.Ord")
	ordExports["unsafeCompareImpl"] = func(lt Any) Any {
		return func(eq Any) Any {
			return func(gt Any) Any {
				return func(x Any) Any {
					return func(y Any) Any {
						xInt := x.(int)
						yInt := y.(int)
						if xInt < yInt {
							return lt
						} else if xInt == yInt {
							return eq
						} else {
							return gt
						}
					}
				}
			}
		}
	}
	// Add the missing ordIntImpl function
	ordExports["ordIntImpl"] = ordExports["unsafeCompareImpl"]
	
	// Main module FFI exports
	mainExports := Foreign("Main")
	mainExports["isQuitKey"] = func(msg_ Any) Any {
		if msg_ == nil {
			return false
		}
		
		// Check if it's a tea.KeyMsg
		if msg, ok := msg_.(tea.Msg); ok {
			if keyMsg, ok := msg.(tea.KeyMsg); ok {
				// Check for Ctrl+C or 'q'
				if keyMsg.Type == tea.KeyCtrlC {
					return true
				}
				if keyMsg.String() == "q" {
					return true
				}
			}
		}
		
		return false
	}
}
