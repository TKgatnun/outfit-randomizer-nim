## Outfit Randomizer - Groups categories into a 2D array and randomizes outfit selection.
## Categories: jackets, trousers, shirts, shoes

import std/strutils
import std/random
import std/sequtils
import std/os
import std/json
import std/terminal
import std/tables

const
  CategoryNames = ["Jackets", "Trousers", "Shirts", "Shoes"]

type WardrobeGrid = seq[seq[string]]

proc readLinePrompt(prompt: string): string =
  stdout.write prompt
  stdout.flushFile()
  stdin.readLine()

proc pause() =
  discard readLinePrompt("\nPress Enter to continue...")

proc readChoice(prompt: string; minVal, maxVal: int): int =
  while true:
    let s = readLinePrompt(prompt).strip()
    try:
      let v = parseInt(s)
      if v >= minVal and v <= maxVal:
        return v
    except ValueError:
      discard
    echo "Please enter a number from ", minVal, " to ", maxVal, "."

proc readNonEmpty(prompt: string): string =
  while true:
    let s = readLinePrompt(prompt).strip()
    if s.len > 0: return s
    echo "Please enter something (not empty)."

proc defaultGrid(): WardrobeGrid =
  result = newSeq[seq[string]](CategoryNames.len)
  for i in 0 ..< result.len:
    result[i] = @[]

proc wardrobePath(): string =
  for p in commandLineParams():
    if p.startsWith("--file="):
      return p.split("=", maxsplit = 1)[1]
    if p.startsWith("--file:"):
      return p.split(":", maxsplit = 1)[1]
  joinPath(getCurrentDir(), "wardrobe.json")

proc gridToJson(grid: WardrobeGrid): JsonNode =
  result = newJObject()
  result["version"] = newJInt(1)
  var cats = newJArray()
  for i, name in CategoryNames:
    var cat = newJObject()
    cat["name"] = newJString(name)
    var items = newJArray()
    for it in grid[i]:
      items.add(newJString(it))
    cat["items"] = items
    cats.add(cat)
  result["categories"] = cats

proc jsonToGrid(node: JsonNode): WardrobeGrid =
  result = defaultGrid()
  if node.kind != JObject: return
  if not node.hasKey("categories"): return
  let cats = node["categories"]
  if cats.kind != JArray: return

  var byName = initTable[string, seq[string]]()
  for c in cats.items:
    if c.kind != JObject: continue
    if not (c.hasKey("name") and c.hasKey("items")): continue
    if c["name"].kind != JString: continue
    if c["items"].kind != JArray: continue
    let name = c["name"].getStr()
    var items: seq[string] = @[]
    for it in c["items"].items:
      if it.kind == JString:
        let s = it.getStr().strip()
        if s.len > 0: items.add(s)
    byName[name] = items

  for i, name in CategoryNames:
    if byName.hasKey(name):
      result[i] = byName[name]

proc loadWardrobe(path: string): WardrobeGrid =
  if fileExists(path):
    try:
      return jsonToGrid(parseJson(readFile(path)))
    except CatchableError:
      echo "Could not read ", path, " (invalid file). Starting with an empty wardrobe."
      return defaultGrid()
  else:
    return defaultGrid()

proc saveWardrobe(path: string; grid: WardrobeGrid) =
  let node = gridToJson(grid)
  try:
    writeFile(path, pretty(node))
  except CatchableError:
    echo "Could not save to ", path, "."

proc parseItemsCsv(line: string): seq[string] =
  result = line.split(',').mapIt(it.strip()).filterIt(it.len > 0)

proc importWardrobeFromPrompts(): WardrobeGrid =
  result = defaultGrid()
  echo "Enter items for each category (comma-separated)."
  echo "Example: denim jacket, bomber, hoodie"
  echo ""
  for i, name in CategoryNames:
    let line = readLinePrompt(name & " (comma-separated): ")
    result[i] = parseItemsCsv(line)

proc randomIndices(grid: seq[seq[string]]): seq[int] =
  result = newSeq[int](grid.len)
  for row in 0 ..< grid.len:
    if grid[row].len > 0:
      result[row] = rand(0 .. grid[row].len - 1)
    else:
      result[row] = 0

proc getOutfit(grid: seq[seq[string]], indices: seq[int]): seq[string] =
  result = newSeq[string](grid.len)
  for row in 0 ..< grid.len:
    if grid[row].len == 0:
      result[row] = "(none)"
    else:
      let idx = min(indices[row], grid[row].len - 1)
      result[row] = grid[row][idx]

proc showWardrobe(grid: WardrobeGrid) =
  echo ""
  echo "--- Your wardrobe ---"
  for row in 0 ..< grid.len:
    stdout.write "  [", row + 1, "] ", CategoryNames[row], ": "
    if grid[row].len == 0:
      stdout.write "(empty)"
    else:
      for col in 0 ..< grid[row].len:
        stdout.write "[", col + 1, "] ", grid[row][col]
        if col < grid[row].len - 1: stdout.write ", "
    echo ""

proc pickCategory(): int =
  echo ""
  echo "Pick a category:"
  for i, name in CategoryNames:
    echo "  ", i + 1, ") ", name
  readChoice("Category (1-" & $CategoryNames.len & "): ", 1, CategoryNames.len) - 1

proc editWardrobe(path: string; grid: var WardrobeGrid) =
  while true:
    echo ""
    echo "=== Edit wardrobe ==="
    echo "  1) Add item"
    echo "  2) Remove item"
    echo "  3) Replace category (bulk)"
    echo "  4) View wardrobe"
    echo "  5) Back"
    let choice = readChoice("Choose (1-5): ", 1, 5)
    case choice
    of 1:
      let c = pickCategory()
      let item = readNonEmpty("Item to add: ")
      grid[c].add(item)
      saveWardrobe(path, grid)
      echo "Saved."
    of 2:
      let c = pickCategory()
      if grid[c].len == 0:
        echo CategoryNames[c], " is empty."
        continue
      echo ""
      echo CategoryNames[c], ":"
      for i, it in grid[c]:
        echo "  ", i + 1, ") ", it
      let idx = readChoice("Remove which item (1-" & $grid[c].len & "): ", 1, grid[c].len) - 1
      let removed = grid[c][idx]
      grid[c].delete(idx)
      saveWardrobe(path, grid)
      echo "Removed \"", removed, "\". Saved."
    of 3:
      let c = pickCategory()
      let line = readLinePrompt("New items for " & CategoryNames[c] & " (comma-separated, blank clears): ")
      grid[c] = parseItemsCsv(line)
      saveWardrobe(path, grid)
      echo "Saved."
    of 4:
      showWardrobe(grid)
      pause()
    else:
      break

proc printTitle() =
  try:
    styledWriteLine(stdout, {styleBright}, "=== Outfit Randomizer ===")
  except CatchableError:
    echo "=== Outfit Randomizer ==="

proc main() =
  randomize()
  let path = wardrobePath()
  var grid = loadWardrobe(path)

  while true:
    echo ""
    printTitle()
    echo "Wardrobe file: ", path
    echo ""
    echo "  1) Randomize outfit"
    echo "  2) View wardrobe"
    echo "  3) Edit wardrobe (add/remove/replace)"
    echo "  4) Import/replace ALL categories (bulk)"
    echo "  5) Reset wardrobe (clear)"
    echo "  6) Exit"

    let choice = readChoice("Choose (1-6): ", 1, 6)
    case choice
    of 1:
      let indices = randomIndices(grid)
      let outfit = getOutfit(grid, indices)

      echo ""
      echo "=== Selected outfit ==="
      for i in 0 ..< outfit.len:
        echo "  ", CategoryNames[i], ": ", outfit[i]

      var missing: seq[string] = @[]
      for i, name in CategoryNames:
        if grid[i].len == 0: missing.add(name)
      if missing.len > 0:
        echo ""
        echo "Note: no items saved yet for: ", missing.join(", ")
        echo "Use 'Edit wardrobe' or 'Import/replace' to add items."
      pause()
    of 2:
      showWardrobe(grid)
      pause()
    of 3:
      editWardrobe(path, grid)
    of 4:
      echo ""
      echo "This will replace ALL categories with new lists."
      let confirm = readLinePrompt("Type YES to continue: ").strip()
      if confirm == "YES":
        grid = importWardrobeFromPrompts()
        saveWardrobe(path, grid)
        echo "Saved to ", path
      else:
        echo "Cancelled."
      pause()
    of 5:
      echo ""
      echo "This will clear your wardrobe file."
      let confirm = readLinePrompt("Type RESET to confirm: ").strip()
      if confirm == "RESET":
        grid = defaultGrid()
        saveWardrobe(path, grid)
        echo "Cleared and saved."
      else:
        echo "Cancelled."
      pause()
    else:
      break

when isMainModule:
  main()
