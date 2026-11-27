Output demo/gifs/convert.gif
Source demo/settings.tape

Hide
Type "nvim --clean -u demo/init.lua demo/files/convert.yaml"
Enter
Sleep 1.5s
Type ":Cap :YamlSort sorts keys; comments stay with their keys"
Enter
Show
Sleep 1.5s
Type ":YamlSort"
Enter
Sleep 2.5s

Hide
Type ":Cap :YamlToJson expands aliases and << merges"
Enter
Show
Sleep 300ms
Type ":YamlToJson"
Enter
Sleep 3s
Type ":q"
Enter

Hide
Type ":Cap :YamlQuery runs a yq expression (needs yq)"
Enter
Show
Sleep 300ms
Type ":YamlQuery explode(.) | .web"
Enter
Sleep 3s
