Output demo/gifs/anchors.gif
Source demo/settings.tape

Hide
Type "nvim --clean -u demo/init.lua demo/files/ci.yaml"
Enter
Sleep 1.5s
Type ":Cap Each alias shows what it refers to; lint works without an LSP"
Enter
Show
Sleep 3s

Hide
Type ":Cap ␣ya: alias → anchor    ␣yA: every alias of an anchor"
Enter
Show
Type "7G"
Type "f*"
Sleep 600ms
Type " ya"
Sleep 1.2s
Type " yA"
Sleep 2s
Type ":cclose"
Enter
Sleep 300ms

Hide
Type ":Cap :YamlRenameAnchor renames the anchor and its aliases"
Enter
Show
Sleep 300ms
Type ":YamlRenameAnchor node"
Enter
Sleep 2.5s

Hide
Type ":Cap Values YAML 1.1 reads differently are flagged"
Enter
Show
Type "15G"
Sleep 2.5s
