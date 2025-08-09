{ name = "bubbletea-basic-example"
, dependencies = 
  [ "effect"
  , "prelude"
  , "maybe"
  , "console"
  , "bubbletea"
  ]
, packages = ./packages.dhall
, sources = [ "src/**/*.purs" ]
, backend = "psgo"
}