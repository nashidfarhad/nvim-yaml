Output demo/gifs/navigate.gif
Source demo/settings.tape

Hide
Type "nvim --clean -u demo/init.lua demo/files/k8s.yaml"
Enter
Sleep 1.5s
Type ":Cap The path at the cursor is in the winbar"
Enter
Show
Sleep 1s
Type@350ms "jjjjjjjjjjjj"
Sleep 1.5s

Hide
Type ":Cap ]k [k: sibling keys    [u ]u: parent and first child"
Enter
Show
Type "gg"
Sleep 500ms
Type@600ms "]k]k]k"
Sleep 500ms
Type@600ms "]u]k]u"
Sleep 500ms
Type@600ms "[u[u"
Sleep 1.5s

Hide
Type ":Cap ]] [[: next and previous document (the label is configurable)"
Enter
Show
Type@900ms "]]]][[[["
Sleep 1.5s

Hide
Type ":Cap :YamlPeek shows the value at a path without moving"
Enter
Show
Sleep 500ms
Type ":YamlPeek spec.template.spec.containers[0].env"
Sleep 500ms
Enter
Sleep 3s
Type "j"
Sleep 1s
