package ffi

import "sync"

// Outbox collects the commands that actions run until the program drains them, appending in place.
type Outbox[A any] = *outbox[A]

type outbox[A any] struct {
	mutex sync.Mutex
	items []A
}

func (box *outbox[A]) Push(item A) {
	box.mutex.Lock()
	box.items = append(box.items, item)
	box.mutex.Unlock()
}

func (box *outbox[A]) Drain() []A {
	box.mutex.Lock()
	items := box.items
	box.items = nil
	box.mutex.Unlock()
	if items == nil {
		return []A{}
	}
	return items
}

func NewOutboxImpl[A any]() *outbox[A] { return &outbox[A]{} }

func PushImpl[A any](box *outbox[A], item A) { box.Push(item) }

func DrainImpl[A any](box *outbox[A]) []A { return box.Drain() }
