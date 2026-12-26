.pragma library

// Turns sway's key bindings into something to read and search.

// What commands are for, the first that fits. Anything else shows as it is, so
// a new binding is never missing, just less pretty.
const known = [
    [/ipc call launcher/, "Action menu", "launcher apps start"],
    [/ipc call wallpaper/, "Wallpaper", "theme background colors dark light"],
    [/ipc call control/, "Toggles", ""],
    [/ipc call session/, "Power options", ""],
    [/ipc call ask/, "Ask AI", "ollama chat question assistant"],
    [/ipc call dnd/, "Do not disturb", "notifications silence quiet"],
    [/ipc call lock/, "Lock screen", "away"],
    [/satty|slurp|grim/, "Screenshot", "capture screen snip picture region"],
    [/swaynag.*exit/, "Log out", ""],
    [/^kill$/, "Close window", "quit kill"],
    [/^reload$/, "Reload sway", "config restart"],
    [/^fullscreen/, "Fullscreen", "maximize"],
    [/^floating toggle/, "Float window", "tiling"],
    [/^layout toggle/, "Layout: side by side", "split tiling"],
    [/^layout tabbed/, "Layout: tabs", "tabbed"],
    [/^layout stacking/, "Layout: stack", "stacking"],
    [/^splith/, "Next window beside", "split horizontal right"],
    [/^splitv/, "Next window below", "split vertical"],
    [/^scratchpad show/, "Show scratchpad", "hidden window"],
    [/^move scratchpad/, "Hide in scratchpad", "minimize window"],
    [/^mode resize/, "Resize windows", "size arrows"],
    [/^focus (left|right|up|down)$/, "Focus another window", "switch move", "Arrows"],
    [/^move (left|right|up|down)$/, "Move window", "swap", "Arrows"],
    [/^workspace number/, "Go to workspace", "switch desktop", "1…0"],
    [/^move container to workspace/, "Send to workspace", "move window desktop", "1…0"]
]

const keyNames = {
    mod4: "Super", mod1: "Alt", control: "Ctrl", ctrl: "Ctrl", shift: "Shift", return: "Enter",
    space: "Space", escape: "Esc", minus: "-", print: "PrtSc"
}

function keys(combo, last) {
    const parts = combo.split("+").map(k => keyNames[k.toLowerCase()] ?? (k.length === 1 ? k.toUpperCase() : k))
    if (last) parts[parts.length - 1] = last
    return parts.join("+")
}

// config: sway's, as text. Gives [{ keys, name, words, command, group }], one
// for each thing to do, in the order above. A group stands for several keys, so
// it can't be run.
function parse(config) {
    const found = []
    let depth = 0
    for (const raw of config.split("\n")) {
        const line = raw.trim()
        const match = depth === 0 && line.match(/^bindsym\s+((?:--\S+\s+)*)(\S+)\s+(.+)$/)
        if (match) {
            const command = match[3].replace(/^exec\s+/, "")
            const rule = known.find(k => k[0].test(command))
            const program = command.split(/\s+/)[0].split("/").pop()
            const isExec = /^exec\s/.test(match[3])
            const name = rule ? rule[1] : isExec ? program[0].toUpperCase() + program.slice(1).replace(/[-_]/g, " ") : command
            const next = {
                keys: keys(match[2], rule?.[3]), name: name, words: rule ? rule[2].split(" ") : [],
                command: match[3], program: isExec ? program : "", group: !!rule?.[3],
                order: rule ? known.indexOf(rule) : known.length
            }
            // Two keys for the same thing: the shorter is easier to remember.
            const twin = found.findIndex(f => f.name === name)
            if (twin < 0) found.push(next)
            else if (next.keys.length < found[twin].keys.length) found[twin] = next
        }
        if (line.endsWith("{")) depth++
        else if (line === "}") depth--
    }
    return found.sort((a, b) => a.order - b.order)
}
