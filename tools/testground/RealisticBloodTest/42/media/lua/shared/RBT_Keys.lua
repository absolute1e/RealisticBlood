-- The two keys of the test ground, in Options, Key Bindings. Nine and zero are on every keyboard, and neither the game nor its hotbar uses them.
require "keyBinding"

if keyBinding then
    table.insert(keyBinding, { value = "[RBTest]" })
    table.insert(keyBinding, { value = "RBTest_Next", key = Keyboard.KEY_0 })
    table.insert(keyBinding, { value = "RBTest_Menu", key = Keyboard.KEY_9 })
end
