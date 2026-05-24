module project.localhost/example

go 1.24.3

replace project.localhost/purescript-native/ffi-loader => ./purescript-native

replace project.localhost/purescript-native/output => ./output

replace github.com/i-am-the-slime/purescript-bubbletea/ffi => ../../ffi

replace github.com/i-am-the-slime/go-ffi => /Users/mark/Developer/go-ffi

replace github.com/purescript-native/go-ffi => github.com/joprice/purescript-native-go-ffi v0.0.0-20230319170919-df001aa880fd
