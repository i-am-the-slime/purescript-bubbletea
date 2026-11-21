package ffi

import (
	"image/color"
	"io"
	"os/exec"
	"sync"
	"time"

	tea "charm.land/bubbletea/v2"
	"github.com/charmbracelet/x/ansi"
	"github.com/i-am-the-slime/iris-go/aff"
)

// PureScript runs under iris-go's baton, one goroutine at a time. Bubble Tea
// calls Init, Update and View, and runs commands, on goroutines of its own, so
// every call into PureScript below takes the baton with aff.Exclusive, and no
// Go call that waits holds it.

type NativeMsg = tea.Msg

type NativeCmd = tea.Cmd

type ViewType = tea.View

type Running = *running

// Cmd is a tree of commands. Leaves that produce a PureScript message take
// the function that turns the message into the program's own, so that `map`
// stays typed: the tree is converted to a tea.Cmd only once it reaches the
// program, where the message type is known.
type Cmd[M any] struct {
	kind     cmdKind
	leaf     func(deliver func(M) tea.Msg) tea.Cmd
	native   tea.Cmd
	children []Cmd[M]
}

type cmdKind uint8

const (
	noCmd cmdKind = iota
	leafCmd
	nativeCmd
	batchCmd
	sequenceCmd
)

// message carries a PureScript message through Bubble Tea.
type message[M any] struct{ value M }

func None[M any]() Cmd[M] { return Cmd[M]{} }

func BatchImpl[M any](cmds []Cmd[M]) Cmd[M] { return Cmd[M]{kind: batchCmd, children: cmds} }

func SequenceImpl[M any](cmds []Cmd[M]) Cmd[M] {
	return Cmd[M]{kind: sequenceCmd, children: cmds}
}

func MapCmd[A, B any](f func(A) B, cmd Cmd[A]) Cmd[B] {
	switch cmd.kind {
	case leafCmd:
		leaf := cmd.leaf
		return Cmd[B]{kind: leafCmd, leaf: func(deliver func(B) tea.Msg) tea.Cmd {
			return leaf(func(a A) tea.Msg { return deliver(f(a)) })
		}}
	case nativeCmd:
		return Cmd[B]{kind: nativeCmd, native: cmd.native}
	case batchCmd, sequenceCmd:
		children := make([]Cmd[B], len(cmd.children))
		for i, child := range cmd.children {
			children[i] = MapCmd(f, child)
		}
		return Cmd[B]{kind: cmd.kind, children: children}
	}
	return Cmd[B]{}
}

func FromNativeImpl[M any](_ []M, native tea.Cmd) Cmd[M] { return FromNative[M](native) }

func FromNative[M any](native tea.Cmd) Cmd[M] {
	if native == nil {
		return Cmd[M]{}
	}
	return Cmd[M]{kind: nativeCmd, native: native}
}

// onBaton delivers a message from a command's goroutine: it computes the
// message, and maps it to the program's, while holding the baton.
func onBaton[M any](deliver func(M) tea.Msg, produce func() M) tea.Msg {
	var delivered tea.Msg
	aff.Exclusive(func() { delivered = deliver(produce()) })
	return delivered
}

func leaf[M any](build func(deliver func(M) tea.Msg) tea.Cmd) Cmd[M] {
	return Cmd[M]{kind: leafCmd, leaf: build}
}

func Emit[M any](value M) Cmd[M] {
	return leaf(func(deliver func(M) tea.Msg) tea.Cmd {
		return func() tea.Msg { return onBaton(deliver, func() M { return value }) }
	})
}

func Perform[M any](effect func() M) Cmd[M] {
	return leaf(func(deliver func(M) tea.Msg) tea.Cmd {
		return func() tea.Msg { return onBaton(deliver, effect) }
	})
}

// PerformAsync starts the PureScript action on the baton and waits, off the
// baton, for its first answer. Later answers are dropped.
func PerformAsync[M any](start func(func(M))) Cmd[M] {
	return leaf(func(deliver func(M) tea.Msg) tea.Cmd {
		return func() tea.Msg {
			answered := make(chan M, 1)
			aff.Exclusive(func() {
				start(func(value M) {
					select {
					case answered <- value:
					default:
					}
				})
			})
			value := <-answered
			return onBaton(deliver, func() M { return value })
		}
	})
}

func AfterImpl[M any](milliseconds float64, value M) Cmd[M] {
	return leaf(func(deliver func(M) tea.Msg) tea.Cmd {
		return tea.Tick(duration(milliseconds), func(time.Time) tea.Msg {
			return onBaton(deliver, func() M { return value })
		})
	})
}

func EveryImpl[M any](milliseconds float64, value M) Cmd[M] {
	return leaf(func(deliver func(M) tea.Msg) tea.Cmd {
		return tea.Every(duration(milliseconds), func(time.Time) tea.Msg {
			return onBaton(deliver, func() M { return value })
		})
	})
}

func ExecImpl[M any](program string, arguments []string, failed func(string) M, finished M) Cmd[M] {
	return leaf(func(deliver func(M) tea.Msg) tea.Cmd {
		return tea.ExecProcess(exec.Command(program, arguments...), func(err error) tea.Msg {
			return onBaton(deliver, func() M {
				if err != nil {
					return failed(err.Error())
				}
				return finished
			})
		})
	})
}

func duration(milliseconds float64) time.Duration {
	return time.Duration(milliseconds * float64(time.Millisecond))
}

func Quit[M any]() Cmd[M]              { return FromNative[M](tea.Quit) }
func Interrupt[M any]() Cmd[M]         { return FromNative[M](tea.Interrupt) }
func Suspend[M any]() Cmd[M]           { return FromNative[M](tea.Suspend) }
func ClearScreen[M any]() Cmd[M]       { return FromNative[M](tea.ClearScreen) }
func RequestWindowSize[M any]() Cmd[M] { return FromNative[M](tea.RequestWindowSize) }
func ReadClipboard[M any]() Cmd[M]     { return FromNative[M](tea.ReadClipboard) }

func PrintlnImpl(line string) tea.Cmd { return tea.Println(line) }

func SetClipboardImpl(text string) tea.Cmd { return tea.SetClipboard(text) }

func toTea[M any](cmd Cmd[M], deliver func(M) tea.Msg) tea.Cmd {
	switch cmd.kind {
	case leafCmd:
		return cmd.leaf(deliver)
	case nativeCmd:
		return cmd.native
	case batchCmd, sequenceCmd:
		children := make([]tea.Cmd, 0, len(cmd.children))
		for _, child := range cmd.children {
			if converted := toTea(child, deliver); converted != nil {
				children = append(children, converted)
			}
		}
		if cmd.kind == batchCmd {
			return tea.Batch(children...)
		}
		return tea.Sequence(children...)
	}
	return nil
}

func deliver[M any](value M) tea.Msg { return message[M]{value} }

// The program

type model[M any] struct {
	init    Cmd[M]
	update  func(tea.Msg) Cmd[M]
	view    func() tea.View
	running *running
}

func (m model[M]) Init() tea.Cmd { return toTea(m.init, deliver[M]) }

func (m model[M]) Update(msg tea.Msg) (tea.Model, tea.Cmd) {
	var next Cmd[M]
	aff.Exclusive(func() { next = m.update(msg) })
	return m, toTea(next, deliver[M])
}

func (m model[M]) View() tea.View {
	var frame tea.View
	aff.Exclusive(func() { frame = m.view() })
	m.running.remember(frame.Content)
	return frame
}

type running struct {
	program *tea.Program
	outbox  chan tea.Msg
	mu      sync.Mutex
	frame   string
}

func (r *running) remember(frame string) {
	r.mu.Lock()
	r.frame = frame
	r.mu.Unlock()
}

// post hands a message to the program in order, without waiting for it.
func (r *running) post(msg tea.Msg) {
	select {
	case r.outbox <- msg:
	default:
		go func() { r.outbox <- msg }()
	}
}

func (r *running) forward() {
	for msg := range r.outbox {
		r.program.Send(msg)
	}
}

// StartImpl runs the program on a goroutine of its own and calls ended or
// failed, on the baton, once it stops. Until then it keeps the program alive.
// Scripted runs (width > 0) read no terminal input and draw nothing.
func StartImpl[M any](
	width int32,
	height int32,
	init Cmd[M],
	update func(tea.Msg) Cmd[M],
	view func() tea.View,
	ended func(),
	failed func(string),
) *running {
	r := &running{outbox: make(chan tea.Msg, 256)}
	options := []tea.ProgramOption{}
	if width > 0 {
		options = append(options,
			tea.WithInput(nil),
			tea.WithOutput(io.Discard),
			tea.WithWindowSize(int(width), int(height)),
			tea.WithoutSignalHandler(),
		)
	}
	r.program = tea.NewProgram(model[M]{init: init, update: update, view: view, running: r}, options...)
	retire := aff.Hold()
	go r.forward()
	go func() {
		_, err := r.program.Run()
		aff.Exclusive(func() {
			if err != nil {
				failed(err.Error())
			} else {
				ended()
			}
		})
		retire()
	}()
	return r
}

func SendImpl[M any](r *running, value M) { r.post(message[M]{value}) }

func SendNativeImpl(r *running, msg tea.Msg) {
	if msg != nil {
		r.post(msg)
	}
}

func StopImpl(r *running) { go r.program.Quit() }

func LastFrameImpl(r *running) string {
	r.mu.Lock()
	defer r.mu.Unlock()
	return r.frame
}

func StripAnsi(text string) string { return ansi.Strip(text) }

// Reading Bubble Tea's messages

const (
	otherEvent int32 = iota
	messageEvent
	keyPressEvent
	keyReleaseEvent
	mouseClickEvent
	mouseReleaseEvent
	mouseWheelEvent
	mouseMotionEvent
	resizeEvent
	pasteEvent
	focusEvent
	blurEvent
	clipboardEvent
)

// KindImpl tells Bubble Tea's messages apart; MessageImpl finds PureScript's.
func KindImpl(msg tea.Msg) int32 {
	switch msg.(type) {
	case tea.KeyPressMsg:
		return keyPressEvent
	case tea.KeyReleaseMsg:
		return keyReleaseEvent
	case tea.MouseClickMsg:
		return mouseClickEvent
	case tea.MouseReleaseMsg:
		return mouseReleaseEvent
	case tea.MouseWheelMsg:
		return mouseWheelEvent
	case tea.MouseMotionMsg:
		return mouseMotionEvent
	case tea.WindowSizeMsg:
		return resizeEvent
	case tea.PasteMsg:
		return pasteEvent
	case tea.FocusMsg:
		return focusEvent
	case tea.BlurMsg:
		return blurEvent
	case tea.ClipboardMsg:
		return clipboardEvent
	}
	return otherEvent
}

func MessageImpl[M any, R any](missing R, found func(M) R, msg tea.Msg) R {
	if carried, ok := msg.(message[M]); ok {
		return found(carried.value)
	}
	return missing
}

func keyOf(msg tea.Msg) tea.Key {
	switch key := msg.(type) {
	case tea.KeyPressMsg:
		return tea.Key(key)
	case tea.KeyReleaseMsg:
		return tea.Key(key)
	}
	return tea.Key{}
}

func KeyCodeImpl(msg tea.Msg) int32      { return int32(keyOf(msg).Code) }
func KeyTextImpl(msg tea.Msg) string     { return keyOf(msg).Text }
func KeystrokeImpl(msg tea.Msg) string   { return keyOf(msg).Keystroke() }
func KeyModifiersImpl(msg tea.Msg) int32 { return int32(keyOf(msg).Mod) }
func KeyRepeatImpl(msg tea.Msg) bool     { return keyOf(msg).IsRepeat }

func mouseOf(msg tea.Msg) tea.Mouse {
	if mouse, ok := msg.(tea.MouseMsg); ok {
		return mouse.Mouse()
	}
	return tea.Mouse{}
}

func MouseXImpl(msg tea.Msg) int32         { return int32(mouseOf(msg).X) }
func MouseYImpl(msg tea.Msg) int32         { return int32(mouseOf(msg).Y) }
func MouseButtonImpl(msg tea.Msg) int32    { return int32(mouseOf(msg).Button) }
func MouseModifiersImpl(msg tea.Msg) int32 { return int32(mouseOf(msg).Mod) }

func WidthImpl(msg tea.Msg) int32 {
	if size, ok := msg.(tea.WindowSizeMsg); ok {
		return int32(size.Width)
	}
	return 0
}

func HeightImpl(msg tea.Msg) int32 {
	if size, ok := msg.(tea.WindowSizeMsg); ok {
		return int32(size.Height)
	}
	return 0
}

func ContentImpl(msg tea.Msg) string {
	switch content := msg.(type) {
	case tea.PasteMsg:
		return content.Content
	case tea.ClipboardMsg:
		return content.Content
	}
	return ""
}

// Building Bubble Tea's messages, for components and scripted runs

func KeyPressNative(code int32, text string, modifiers int32, repeat bool) tea.Msg {
	return tea.KeyPressMsg(tea.Key{Code: rune(code), Text: text, Mod: tea.KeyMod(modifiers), IsRepeat: repeat})
}

func KeyReleaseNative(code int32, text string, modifiers int32) tea.Msg {
	return tea.KeyReleaseMsg(tea.Key{Code: rune(code), Text: text, Mod: tea.KeyMod(modifiers)})
}

func MouseNative(kind int32, x int32, y int32, button int32, modifiers int32) tea.Msg {
	mouse := tea.Mouse{X: int(x), Y: int(y), Button: tea.MouseButton(button), Mod: tea.KeyMod(modifiers)}
	switch kind {
	case mouseReleaseEvent:
		return tea.MouseReleaseMsg(mouse)
	case mouseWheelEvent:
		return tea.MouseWheelMsg(mouse)
	case mouseMotionEvent:
		return tea.MouseMotionMsg(mouse)
	}
	return tea.MouseClickMsg(mouse)
}

func ResizeNative(width int32, height int32) tea.Msg {
	return tea.WindowSizeMsg{Width: int(width), Height: int(height)}
}

func PasteNative(text string) tea.Msg { return tea.PasteMsg{Content: text} }

func ClipboardNative(text string) tea.Msg { return tea.ClipboardMsg{Content: text} }

func FocusNative() tea.Msg { return tea.FocusMsg{} }

func BlurNative() tea.Msg { return tea.BlurMsg{} }

func NoNative() tea.Msg { return nil }

const (
	ModShift int32 = int32(tea.ModShift)
	ModAlt   int32 = int32(tea.ModAlt)
	ModCtrl  int32 = int32(tea.ModCtrl)
	ModMeta  int32 = int32(tea.ModMeta)
	ModHyper int32 = int32(tea.ModHyper)
	ModSuper int32 = int32(tea.ModSuper)
)

const (
	MouseNone       int32 = int32(tea.MouseNone)
	MouseLeft       int32 = int32(tea.MouseLeft)
	MouseMiddle     int32 = int32(tea.MouseMiddle)
	MouseRight      int32 = int32(tea.MouseRight)
	MouseWheelUp    int32 = int32(tea.MouseWheelUp)
	MouseWheelDown  int32 = int32(tea.MouseWheelDown)
	MouseWheelLeft  int32 = int32(tea.MouseWheelLeft)
	MouseWheelRight int32 = int32(tea.MouseWheelRight)
	MouseBackward   int32 = int32(tea.MouseBackward)
	MouseForward    int32 = int32(tea.MouseForward)
)

// Views

func ViewImpl(content string) tea.View { return tea.NewView(content) }

func AltScreen(view tea.View) tea.View {
	view.AltScreen = true
	return view
}

func WindowTitleImpl(title string, view tea.View) tea.View {
	view.WindowTitle = title
	return view
}

func BackgroundImpl(background color.Color, view tea.View) tea.View {
	view.BackgroundColor = background
	return view
}

func ForegroundImpl(foreground color.Color, view tea.View) tea.View {
	view.ForegroundColor = foreground
	return view
}

// MouseModeImpl: 1 reports clicks, wheel and drags, 2 every motion too.
func MouseModeImpl(mode int32, view tea.View) tea.View {
	switch mode {
	case 1:
		view.MouseMode = tea.MouseModeCellMotion
	case 2:
		view.MouseMode = tea.MouseModeAllMotion
	default:
		view.MouseMode = tea.MouseModeNone
	}
	return view
}

func ReportFocus(view tea.View) tea.View {
	view.ReportFocus = true
	return view
}

func CursorImpl(x int32, y int32, view tea.View) tea.View {
	view.Cursor = tea.NewCursor(int(x), int(y))
	return view
}

func ViewContentImpl(view tea.View) string { return view.Content }
