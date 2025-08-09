# Hello World Example

This is a simple Hello World example demonstrating purescript-native with the Go backend.

## Running This Example

This example can be built and run directly from this directory.

### Prerequisites

- [purescript-native Go backend compiler](https://github.com/andyarvanitis/purescript-native) 
- Spago package manager

### Building and Running

```bash
# From the examples/basic directory
spago build
go build -o Main output/Main/Main.go
./Main
```

## What the Example Does

This simple program demonstrates:

1. Basic PureScript syntax and structure
2. The Effect system for side effects
3. Console output using Effect.Console
4. String concatenation with the Semigroup operator (`<>`)
5. Let bindings for local variables

The program outputs several messages to the console and then exits successfully.