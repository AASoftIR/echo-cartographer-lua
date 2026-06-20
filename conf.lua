function love.conf(t)
  t.identity = "echo_cartographer"
  t.version = "11.5"
  t.console = true
  t.window.title = "Echo Cartographer"
  t.window.width = 1024
  t.window.height = 768
  t.window.resizable = false
  t.window.vsync = 1
  t.modules.physics = false
end
