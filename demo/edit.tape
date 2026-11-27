Output demo/gifs/edit.gif
Source demo/settings.tape

Hide
Type "nvim --clean -u demo/init.lua demo/files/service.yaml"
Enter
Sleep 1.5s
Type ":Cap <CR> continues a list; <CR> on an empty - ends it"
Enter
Show
Sleep 1s
Type "16G"
Sleep 500ms
Type "A"
Enter
Type "beta"
Enter
Sleep 400ms
Enter
Sleep 400ms
Type "owner: platform"
Escape
Sleep 1.5s

Hide
Type ":Cap Alt-j / Alt-k move a key with its children"
Enter
Show
Type "11G"
Sleep 600ms
Ctrl+k
Sleep 1s
Type "4G"
Sleep 600ms
Ctrl+j
Sleep 1.2s

Hide
Type ":Cap iy ay: the key and value pair as a text object"
Enter
Show
Type "4G"
Sleep 400ms
Type@400ms "vay"
Sleep 1.2s
Escape
Sleep 300ms

Hide
Type ":Cap ␣yt: flow ↔ block    ␣yq: quotes    ␣ym: | and > strings"
Enter
Show
Type "13G"
Sleep 500ms
Type " yt"
Sleep 1.2s
Type "G$"
Sleep 400ms
Type " yq"
Sleep 1.2s
Type " yq"
Sleep 1.2s
Type " ym"
Sleep 1.2s
Type " ym"
Sleep 1.2s

Hide
Type ":Cap :YamlSet creates missing keys"
Enter
Show
Sleep 300ms
Type ":YamlSet resources.requests.cpu 250m"
Enter
Sleep 2.5s
