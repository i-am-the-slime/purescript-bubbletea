module project.localhost/example

go 1.24.3

replace project.localhost/purescript-native/ffi-loader => ./purescript-native

replace project.localhost/purescript-native/output => ./output

replace github.com/i-am-the-slime/purescript-bubbletea/ffi => ../../ffi

replace github.com/i-am-the-slime/purescript-lipgloss/ffi => ../../../purescript-lipgloss/ffi

replace github.com/i-am-the-slime/go-ffi => /Users/mark/Developer/go-ffi

replace github.com/purescript-native/go-ffi => github.com/joprice/purescript-native-go-ffi v0.0.0-20230319170919-df001aa880fd

require (
	github.com/charmbracelet/bubbletea/v2 v2.0.0-beta.5 // indirect
	github.com/charmbracelet/colorprofile v0.3.2 // indirect
	github.com/charmbracelet/lipgloss/v2 v2.0.0-beta.1 // indirect
	github.com/charmbracelet/ultraviolet v0.0.0-20251017140847-d4ace4d6e731 // indirect
	github.com/charmbracelet/x/ansi v0.10.2 // indirect
	github.com/charmbracelet/x/cellbuf v0.0.13 // indirect
	github.com/charmbracelet/x/term v0.2.1 // indirect
	github.com/charmbracelet/x/termios v0.1.1 // indirect
	github.com/charmbracelet/x/windows v0.2.2 // indirect
	github.com/dlclark/regexp2 v1.4.0 // indirect
	github.com/i-am-the-slime/go-ffi v0.0.0-00010101000000-000000000000 // indirect
	github.com/i-am-the-slime/purescript-bubbletea/ffi v0.0.0-00010101000000-000000000000 // indirect
	github.com/i-am-the-slime/purescript-lipgloss/ffi v0.0.0-00010101000000-000000000000 // indirect
	github.com/lucasb-eyer/go-colorful v1.3.0 // indirect
	github.com/mattn/go-runewidth v0.0.17 // indirect
	github.com/muesli/cancelreader v0.2.2 // indirect
	github.com/purescript-native/go-runtime v0.1.2 // indirect
	github.com/rivo/uniseg v0.4.7 // indirect
	github.com/xo/terminfo v0.0.0-20220910002029-abceb7e1c41e // indirect
	golang.org/x/sync v0.17.0 // indirect
	golang.org/x/sys v0.37.0 // indirect
	project.localhost/purescript-native/ffi-loader v0.0.0-00010101000000-000000000000 // indirect
	project.localhost/purescript-native/output v0.0.0-00010101000000-000000000000 // indirect
)
