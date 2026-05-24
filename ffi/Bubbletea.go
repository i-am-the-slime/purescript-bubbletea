package bubbletea

import (
	"fmt"
	"image/color"
	"os/exec"
	"reflect"
	"strconv"
	"strings"
	"time"

	tea "github.com/charmbracelet/bubbletea/v2"
	. "github.com/purescript-native/go-runtime"
)

// mappedCmd applies f to the eventual UserMsg payload of cmd. tea.Batch /
// tea.Sequence pass through structurally: each inner cmd gets mapped
// individually so the runtime can still expand them natively. Without this,
// `map Wrap (component.Start)` silently drops the wrap on every tick because
// the outer cmd returns a BatchMsg/sequenceMsg, not a UserMsg.
func mappedCmd(inner tea.Cmd, f func(Any) Any) tea.Cmd {
	if inner == nil {
		return nil
	}
	return tea.Cmd(func() tea.Msg {
		r := inner()
		if r == nil {
			return nil
		}
		if u, ok := r.(UserMsg); ok {
			return UserMsg{Msg: f(u.Msg)}
		}
		if b, ok := r.(tea.BatchMsg); ok {
			out := make(tea.BatchMsg, len(b))
			for i, c := range b {
				out[i] = mappedCmd(c, f)
			}
			return out
		}
		if cmds, ok := asSequenceMsg(r); ok {
			out := make([]tea.Cmd, len(cmds))
			for i, c := range cmds {
				out[i] = mappedCmd(c, f)
			}
			return tea.Sequence(out...)()
		}
		return r
	})
}

func asSequenceMsg(m tea.Msg) ([]tea.Cmd, bool) {
	t := reflect.TypeOf(m)
	if t == nil || t.Kind() != reflect.Slice || t.Name() != "sequenceMsg" {
		return nil, false
	}
	rv := reflect.ValueOf(m)
	out := make([]tea.Cmd, rv.Len())
	for i := 0; i < rv.Len(); i++ {
		c, ok := rv.Index(i).Interface().(tea.Cmd)
		if !ok {
			return nil, false
		}
		out[i] = c
	}
	return out, true
}

// UserMsg wraps a PureScript-side user message so the runtime can
// distinguish it from bubbletea's built-in system messages.
type UserMsg struct{ Msg Any }

type teaModel struct {
	data    Any
	initCmd Any
	update  Any
	view    Any
}

func (m teaModel) Init() tea.Cmd {
	if m.initCmd == nil {
		return nil
	}
	return m.initCmd.(tea.Cmd)
}

func (m teaModel) Update(rawMsg tea.Msg) (tea.Model, tea.Cmd) {
	either := wrapMsg(rawMsg)
	if either == nil {
		return m, nil
	}
	result := Apply(m.update, m.data, either).(Dict)
	m.data = result["value0"]
	cmd := result["value1"]
	if cmd == nil {
		return m, nil
	}
	return m, cmd.(tea.Cmd)
}

func (m teaModel) View() tea.View {
	spec := Apply(m.view, m.data).(Dict)
	v := tea.NewView(spec["content"].(string))
	if spec["altScreen"].(bool) {
		v.AltScreen = true
	}
	if t := unwrapMaybeString(spec["windowTitle"]); t != "" {
		v.WindowTitle = t
	}
	if cur := unwrapMaybeDict(spec["cursor"]); cur != nil {
		v.Cursor = buildCursor(cur)
	}
	if bg := unwrapMaybeString(spec["backgroundColor"]); bg != "" {
		if c := parseHexColor(bg); c != nil {
			v.BackgroundColor = c
		}
	}
	if fg := unwrapMaybeString(spec["foregroundColor"]); fg != "" {
		if c := parseHexColor(fg); c != nil {
			v.ForegroundColor = c
		}
	}
	v.MouseMode = parseMouseMode(spec["mouseMode"])
	v.ReportFocus = spec["reportFocus"].(bool)
	v.DisableBracketedPasteMode = spec["disableBracketedPaste"].(bool)
	v.DisableKeyEnhancements = spec["disableKeyEnhancements"].(bool)
	v.KeyReleases = spec["keyReleases"].(bool)
	v.UniformKeyLayout = spec["uniformKeyLayout"].(bool)
	return v
}

func buildCursor(d Dict) *tea.Cursor {
	c := tea.NewCursor(d["x"].(int), d["y"].(int))
	c.Blink = d["blink"].(bool)
	c.Shape = parseCursorShape(d["shape"])
	if col := unwrapMaybeString(d["color"]); col != "" {
		if rgb := parseHexColor(col); rgb != nil {
			c.Color = rgb
		}
	}
	return c
}

func parseCursorShape(v Any) tea.CursorShape {
	d, ok := v.(Dict)
	if !ok {
		return tea.CursorBlock
	}
	if d["CursorUnderline"] == true {
		return tea.CursorUnderline
	}
	if d["CursorBar"] == true {
		return tea.CursorBar
	}
	return tea.CursorBlock
}

func parseMouseMode(v Any) tea.MouseMode {
	d, ok := v.(Dict)
	if !ok {
		return tea.MouseModeNone
	}
	if d["MouseModeCellMotion"] == true {
		return tea.MouseModeCellMotion
	}
	if d["MouseModeAllMotion"] == true {
		return tea.MouseModeAllMotion
	}
	return tea.MouseModeNone
}

func unwrapMaybeString(v Any) string {
	d, ok := v.(Dict)
	if !ok {
		return ""
	}
	if d["Just"] == true {
		if s, ok := d["value0"].(string); ok {
			return s
		}
	}
	return ""
}

func unwrapMaybeDict(v Any) Dict {
	d, ok := v.(Dict)
	if !ok {
		return nil
	}
	if d["Just"] == true {
		if inner, ok := d["value0"].(Dict); ok {
			return inner
		}
	}
	return nil
}

func parseHexColor(s string) color.Color {
	s = strings.TrimPrefix(s, "#")
	if len(s) != 6 {
		return nil
	}
	r, e1 := strconv.ParseUint(s[0:2], 16, 8)
	g, e2 := strconv.ParseUint(s[2:4], 16, 8)
	b, e3 := strconv.ParseUint(s[4:6], 16, 8)
	if e1 != nil || e2 != nil || e3 != nil {
		return nil
	}
	return color.RGBA{R: uint8(r), G: uint8(g), B: uint8(b), A: 0xff}
}

func wrapMsg(raw tea.Msg) Any {
	switch m := raw.(type) {
	case UserMsg:
		return right(m.Msg)
	case tea.KeyPressMsg:
		return left(sysWithRaw(sysCtor("KeyPress", keyToDict(tea.Key(m))), raw))
	case tea.KeyReleaseMsg:
		return left(sysWithRaw(sysCtor("KeyRelease", keyToDict(tea.Key(m))), raw))
	case tea.WindowSizeMsg:
		return left(sysWithRaw(sysCtor("Resize", Dict{"width": m.Width, "height": m.Height}), raw))
	case tea.MouseClickMsg:
		return left(sysWithRaw(sysCtor("Mouse", mouseToDict(tea.Mouse(m), "MousePress")), raw))
	case tea.MouseReleaseMsg:
		return left(sysWithRaw(sysCtor("Mouse", mouseToDict(tea.Mouse(m), "MouseRelease")), raw))
	case tea.MouseMotionMsg:
		return left(sysWithRaw(sysCtor("Mouse", mouseToDict(tea.Mouse(m), "MouseMotion")), raw))
	case tea.MouseWheelMsg:
		return left(sysWithRaw(sysCtor("Mouse", mouseToDict(tea.Mouse(m), "MouseWheel")), raw))
	case tea.FocusMsg:
		return left(sysWithRaw(sysNullary("Focus"), raw))
	case tea.BlurMsg:
		return left(sysWithRaw(sysNullary("Blur"), raw))
	case tea.PasteMsg:
		return left(sysWithRaw(sysCtor("Paste", string(m)), raw))
	case tea.CursorPositionMsg:
		return left(sysWithRaw(sysCtor("CursorPosition", Dict{"row": m.Y, "col": m.X}), raw))
	case tea.BackgroundColorMsg:
		return left(sysWithRaw(sysCtor("BackgroundColor", colorHex(m.Color)), raw))
	case tea.ForegroundColorMsg:
		return left(sysWithRaw(sysCtor("ForegroundColor", colorHex(m.Color)), raw))
	}
	// Unrecognized native msgs are built-in bubbletea state we don't expose
	// (color profile detection, terminal capabilities, etc.). Drop them —
	// component cmd outputs must wrap themselves in UserMsg so they hit the
	// UserMsg case above.
	return nil
}

func left(v Any) Dict  { return Dict{"Left": true, "value0": v} }
func right(v Any) Dict { return Dict{"Right": true, "value0": v} }

func sysCtor(name string, payload Any) Dict {
	return Dict{name: true, "value0": payload}
}

func sysNullary(name string) Dict { return Dict{name: true} }

// sysWithRaw stashes the original native tea.Msg on a SystemMsg dict so that
// component FFIs can forward it to their underlying Update (e.g. textinput
// needs the original tea.KeyPressMsg, not the PS-side key dict). PS pattern
// matching ignores the "_raw" key.
func sysWithRaw(d Dict, raw tea.Msg) Dict {
	d["_raw"] = raw
	return d
}

// SysMsgRaw extracts the native tea.Msg stashed by sysWithRaw. Exposed to
// other FFI packages so component bindings (textinput, viewport, etc.) can
// forward a SystemMsg dict into their bubbles-side Update.
func SysMsgRaw(sys Any) tea.Msg {
	d, ok := sys.(Dict)
	if !ok {
		return nil
	}
	r, ok := d["_raw"]
	if !ok || r == nil {
		return nil
	}
	return r.(tea.Msg)
}

func keyToDict(k tea.Key) Dict {
	return Dict{
		"code":        int(k.Code),
		"text":        k.Text,
		"mod":         modToDict(k.Mod),
		"baseCode":    int(k.BaseCode),
		"shiftedCode": int(k.ShiftedCode),
		"isRepeat":    k.IsRepeat,
	}
}

func modToDict(m tea.KeyMod) Dict {
	return Dict{
		"shift":      m&tea.ModShift != 0,
		"alt":        m&tea.ModAlt != 0,
		"ctrl":       m&tea.ModCtrl != 0,
		"meta":       m&tea.ModMeta != 0,
		"hyper":      m&tea.ModHyper != 0,
		"super":      m&tea.ModSuper != 0,
		"capsLock":   m&tea.ModCapsLock != 0,
		"numLock":    m&tea.ModNumLock != 0,
		"scrollLock": m&tea.ModScrollLock != 0,
	}
}

func mouseToDict(mo tea.Mouse, action string) Dict {
	return Dict{
		"x":      mo.X,
		"y":      mo.Y,
		"button": mouseButtonCtor(mo.Button),
		"action": Dict{action: true},
		"mod":    modToDict(mo.Mod),
	}
}

func mouseButtonCtor(b tea.MouseButton) Dict {
	name := "MouseNone"
	switch b {
	case tea.MouseLeft:
		name = "MouseLeft"
	case tea.MouseMiddle:
		name = "MouseMiddle"
	case tea.MouseRight:
		name = "MouseRight"
	case tea.MouseBackward:
		name = "MouseBackward"
	case tea.MouseForward:
		name = "MouseForward"
	case tea.MouseWheelUp:
		name = "MouseWheelUp"
	case tea.MouseWheelDown:
		name = "MouseWheelDown"
	case tea.MouseWheelLeft:
		name = "MouseWheelLeft"
	case tea.MouseWheelRight:
		name = "MouseWheelRight"
	}
	return Dict{name: true}
}

func colorHex(c color.Color) string {
	if c == nil {
		return ""
	}
	r, g, b, _ := c.RGBA()
	return fmt.Sprintf("#%02x%02x%02x", r>>8, g>>8, b>>8)
}

func init() {
	exports := Foreign("Bubbletea")

	exports["newProgramImpl"] = func(args_ Any) Any {
		args := args_.(Dict)
		initTuple := args["init"].(Dict)
		initialModel := initTuple["value0"]
		initialCmd := initTuple["value1"]

		opts := args["options"].(Dict)

		m := teaModel{
			data:    initialModel,
			initCmd: initialCmd,
			update:  args["update"],
			view:    args["view"],
		}

		programOpts := []tea.ProgramOption{}
		if opts["withoutSignalHandler"].(bool) {
			programOpts = append(programOpts, tea.WithoutSignalHandler())
		}
		if opts["withoutCatchPanics"].(bool) {
			programOpts = append(programOpts, tea.WithoutCatchPanics())
		}
		if opts["withoutRenderer"].(bool) {
			programOpts = append(programOpts, tea.WithoutRenderer())
		}
		if fps, ok := opts["fps"].(int); ok && fps > 0 {
			programOpts = append(programOpts, tea.WithFPS(fps))
		}

		return tea.NewProgram(m, programOpts...)
	}

	exports["runProgramImpl"] = func(program_ Any) Any {
		program := program_.(*tea.Program)
		_, err := program.Run()
		if err != nil {
			return Dict{"Left": true, "value0": err.Error()}
		}
		return Dict{"Right": true, "value0": nil}
	}

	exports["sendImpl"] = func(program_, msg_ Any) Any {
		program := program_.(*tea.Program)
		program.Send(UserMsg{Msg: msg_})
		return nil
	}

	exports["none"] = tea.Cmd(nil)

	exports["batchImpl"] = func(cmds_ Any) Any {
		cmds := cmds_.([]Any)
		teaCmds := make([]tea.Cmd, 0, len(cmds))
		for _, c := range cmds {
			if c == nil {
				continue
			}
			teaCmds = append(teaCmds, c.(tea.Cmd))
		}
		return tea.Batch(teaCmds...)
	}

	exports["sequenceImpl"] = func(cmds_ Any) Any {
		cmds := cmds_.([]Any)
		teaCmds := make([]tea.Cmd, 0, len(cmds))
		for _, c := range cmds {
			if c == nil {
				continue
			}
			teaCmds = append(teaCmds, c.(tea.Cmd))
		}
		return tea.Sequence(teaCmds...)
	}

	exports["pureCmdImpl"] = func(msg_ Any) Any {
		msg := msg_
		return tea.Cmd(func() tea.Msg { return UserMsg{Msg: msg} })
	}

	exports["mapCmdImpl"] = func(f_, cmd_ Any) Any {
		if cmd_ == nil {
			return tea.Cmd(nil)
		}
		f := f_.(func(Any) Any)
		inner := cmd_.(tea.Cmd)
		if inner == nil {
			return tea.Cmd(nil)
		}
		return mappedCmd(inner, f)
	}

	exports["applyCmdImpl"] = func(cmdF_, cmdA_ Any) Any {
		if cmdF_ == nil || cmdA_ == nil {
			return tea.Cmd(nil)
		}
		cmdF := cmdF_.(tea.Cmd)
		cmdA := cmdA_.(tea.Cmd)
		if cmdF == nil || cmdA == nil {
			return tea.Cmd(nil)
		}
		return tea.Cmd(func() tea.Msg {
			mf := cmdF()
			if mf == nil {
				return nil
			}
			uf, ok := mf.(UserMsg)
			if !ok {
				return mf
			}
			f := uf.Msg.(func(Any) Any)
			ma := cmdA()
			if ma == nil {
				return nil
			}
			ua, ok := ma.(UserMsg)
			if !ok {
				return ma
			}
			return UserMsg{Msg: f(ua.Msg)}
		})
	}

	exports["quit"] = tea.Cmd(tea.Quit)
	exports["interrupt"] = tea.Cmd(tea.Interrupt)
	exports["suspend"] = tea.Cmd(tea.Suspend)
	exports["clearScreen"] = tea.Cmd(tea.ClearScreen)
	exports["requestWindowSize"] = tea.Cmd(tea.RequestWindowSize)
	exports["requestCursorPosition"] = tea.Cmd(tea.RequestCursorPosition)
	exports["readClipboard"] = tea.Cmd(tea.ReadClipboard)
	exports["readPrimaryClipboard"] = tea.Cmd(tea.ReadPrimaryClipboard)

	exports["setClipboardImpl"] = func(s_ Any) Any {
		return tea.SetClipboard(s_.(string))
	}
	exports["setPrimaryClipboardImpl"] = func(s_ Any) Any {
		return tea.SetPrimaryClipboard(s_.(string))
	}

	exports["execEffectImpl"] = func(eff_ Any) Any {
		eff := eff_.(func() Any)
		return tea.Cmd(func() tea.Msg {
			return UserMsg{Msg: eff()}
		})
	}

	// execAsyncImpl :: ((msg -> Effect Unit) -> Effect Unit) -> Cmd msg
	// PS hands us a "register" Effect that, when run, will eventually call the
	// resolve callback exactly once. The tea.Cmd blocks in its goroutine on a
	// 1-buffered channel until that happens.
	exports["execAsyncImpl"] = func(register_ Any) Any {
		register := register_.(func(Any) Any)
		return tea.Cmd(func() tea.Msg {
			ch := make(chan Any, 1)
			resolve := func(msg Any) Any {
				return func() Any {
					select {
					case ch <- msg:
					default:
					}
					return nil
				}
			}
			runRegister := register(resolve).(func() Any)
			runRegister()
			return UserMsg{Msg: <-ch}
		})
	}

	exports["tickImpl"] = func(ms_, eff_ Any) Any {
		ms := ms_.(float64)
		eff := eff_.(func() Any)
		dur := time.Duration(ms) * time.Millisecond
		return tea.Tick(dur, func(_ time.Time) tea.Msg {
			return UserMsg{Msg: eff()}
		})
	}

	exports["everyImpl"] = func(ms_, eff_ Any) Any {
		ms := ms_.(float64)
		eff := eff_.(func() Any)
		dur := time.Duration(ms) * time.Millisecond
		return tea.Every(dur, func(_ time.Time) tea.Msg {
			return UserMsg{Msg: eff()}
		})
	}

	exports["printlnImpl"] = func(s_ Any) Any {
		return tea.Println(s_.(string))
	}

	exports["printfImpl"] = func(tmpl_, args_ Any) Any {
		tmpl := tmpl_.(string)
		argsArr := args_.([]Any)
		args := make([]any, len(argsArr))
		for i, a := range argsArr {
			args[i] = a
		}
		return tea.Printf(tmpl, args...)
	}

	exports["execProcessImpl"] = func(cmd_, args_, k_ Any) Any {
		cmdStr := cmd_.(string)
		argsArr := args_.([]Any)
		argv := make([]string, len(argsArr))
		for i, a := range argsArr {
			argv[i] = a.(string)
		}
		k := k_.(func(Any) Any)
		c := exec.Command(cmdStr, argv...)
		return tea.ExecProcess(c, func(err error) tea.Msg {
			var arg Any
			if err == nil {
				arg = Dict{"Nothing": true}
			} else {
				arg = Dict{"Just": true, "value0": err.Error()}
			}
			runEff := k(arg).(func() Any)
			return UserMsg{Msg: runEff()}
		})
	}

	exports["keyEnter"] = int('\r')
	exports["keyTab"] = int('\t')
	exports["keyBackspace"] = int('\x7f')
	exports["keyEsc"] = int('\x1b')
	exports["keySpace"] = int(' ')
	exports["keyDelete"] = int(tea.KeyDelete)
	exports["keyUp"] = int(tea.KeyUp)
	exports["keyDown"] = int(tea.KeyDown)
	exports["keyLeft"] = int(tea.KeyLeft)
	exports["keyRight"] = int(tea.KeyRight)
	exports["keyHome"] = int(tea.KeyHome)
	exports["keyEnd"] = int(tea.KeyEnd)
	exports["keyPgUp"] = int(tea.KeyPgUp)
	exports["keyPgDown"] = int(tea.KeyPgDown)
	exports["keyInsert"] = int(tea.KeyInsert)

	exports["keyFImpl"] = func(n_ Any) Any {
		fKeys := []rune{
			tea.KeyF1, tea.KeyF2, tea.KeyF3, tea.KeyF4, tea.KeyF5, tea.KeyF6,
			tea.KeyF7, tea.KeyF8, tea.KeyF9, tea.KeyF10, tea.KeyF11, tea.KeyF12,
		}
		n := n_.(int)
		if n < 1 || n > len(fKeys) {
			return 0
		}
		return int(fKeys[n-1])
	}
}
