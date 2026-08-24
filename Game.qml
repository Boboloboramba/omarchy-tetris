import Quickshell
import Quickshell.Io
import QtMultimedia
import QtQuick
import "PixelFont.js" as PixelFont

Item {
  id: root

  property var shell: null
  property var onExit: null

  property int cols: 10
  property int rows: 20
  property int cellSize: 0
  property real boardX: 0
  property real boardY: 0

  property string state: "title"
  property bool paused: false
  property bool active: false
  property int score: 0
  property int level: 1
  property int lines: 0
  property int highScore: 0

  // 1D board array: board[r * cols + c] = "" or piece type char
  // Using a flat array + version counter so QML detects every change.
  property var board: []
  property int boardVersion: 0

  property string curType: ""
  property int curRot: 0
  property int curX: 0
  property int curY: 0
  property var curCells: []

  property string holdType: ""
  property bool holdUsed: false
  property var bag: []
  property var nextQueue: []

  property real dropTimer: 0
  property real dropInterval: 0.8
  property real lockDelay: 0.5
  property real lockTimer: 0
  property bool locking: false
  property real dasTimer: 0
  property int dasDir: 0
  property real dasDelay: 0.16
  property real dasRepeat: 0.05

  property bool keyLeft: false
  property bool keyRight: false
  property bool keyDown: false
  property string lastKey: ""
  property bool keyFocus: false

  property var clearingRows: []
  property real clearAnimTimer: 0
  property real clearAnimDuration: 0.35

  // Pending lock data (written to board after clear animation)
  property var pendingCells: []
  property string pendingType: ""

  property var pieceColors: ({
    "I": ["#00f0f0", "#008b8b"],
    "O": ["#f0f000", "#b8a000"],
    "T": ["#a000f0", "#6a00a0"],
    "S": ["#00f000", "#008b00"],
    "Z": ["#f00000", "#8b0000"],
    "J": ["#0000f0", "#00008b"],
    "L": ["#f0a000", "#b07000"]
  })

  property var glowColors: ({
    "I": "#00ffff", "O": "#ffff00", "T": "#cc44ff",
    "S": "#44ff44", "Z": "#ff4444", "J": "#4488ff", "L": "#ffaa44"
  })

  // Tetromino shapes[type][rot] = [[row, col], ...]
  property var shapes: ({
    "I": [[[0,0],[0,1],[0,2],[0,3]],[[0,0],[1,0],[2,0],[3,0]],[[0,0],[0,1],[0,2],[0,3]],[[0,0],[1,0],[2,0],[3,0]]],
    "O": [[[0,0],[0,1],[1,0],[1,1]],[[0,0],[0,1],[1,0],[1,1]],[[0,0],[0,1],[1,0],[1,1]],[[0,0],[0,1],[1,0],[1,1]]],
    "T": [[[0,0],[0,1],[0,2],[1,1]],[[0,0],[1,0],[2,0],[1,1]],[[1,0],[1,1],[1,2],[0,1]],[[0,0],[1,0],[2,0],[1,-1]]],
    "S": [[[0,1],[0,2],[1,0],[1,1]],[[0,0],[1,0],[1,1],[2,1]],[[0,1],[0,2],[1,0],[1,1]],[[0,0],[1,0],[1,1],[2,1]]],
    "Z": [[[0,0],[0,1],[1,1],[1,2]],[[0,1],[1,0],[1,1],[2,0]],[[0,0],[0,1],[1,1],[1,2]],[[0,1],[1,0],[1,1],[2,0]]],
    "J": [[[0,0],[1,0],[1,1],[1,2]],[[0,0],[0,1],[1,0],[2,0]],[[0,0],[0,1],[0,2],[1,2]],[[0,0],[1,0],[2,0],[2,-1]]],
    "L": [[[0,2],[1,0],[1,1],[1,2]],[[0,0],[1,0],[2,0],[2,1]],[[0,0],[0,1],[0,2],[1,0]],[[0,0],[0,1],[1,1],[2,1]]]
  })

  property var wallKicks: [[0,0],[-1,0],[1,0],[0,-1],[-1,-1],[1,-1],[-2,0],[2,0]]

  ListModel { id: particleModel }
  Component {
    id: particleDelegate
    Particle {
      px: model.px; py: model.py; vx: model.vx; vy: model.vy
      gravity: model.gravity; drag: model.drag; life: model.life
      age: model.age; size: model.size; color: model.color
    }
  }

  SoundEffect { id: sMove; source: "sounds/move.wav"; volume: 0.35 }
  SoundEffect { id: sRotate; source: "sounds/rotate.wav"; volume: 0.4 }
  SoundEffect { id: sSoftDrop; source: "sounds/softdrop.wav"; volume: 0.4 }
  SoundEffect { id: sHardDrop; source: "sounds/harddrop.wav"; volume: 0.65 }
  SoundEffect { id: sLock; source: "sounds/lock.wav"; volume: 0.5 }
  SoundEffect { id: sHold; source: "sounds/hold.wav"; volume: 0.35 }
  SoundEffect { id: sClear1; source: "sounds/clear1.wav"; volume: 0.6 }
  SoundEffect { id: sClear2; source: "sounds/clear2.wav"; volume: 0.65 }
  SoundEffect { id: sClear3; source: "sounds/clear3.wav"; volume: 0.7 }
  SoundEffect { id: sTetris; source: "sounds/tetris.wav"; volume: 0.75 }
  SoundEffect { id: sLevelUp; source: "sounds/levelup.wav"; volume: 0.7 }
  SoundEffect { id: sGameOver; source: "sounds/gameover.wav"; volume: 0.7 }
  SoundEffect { id: sUi; source: "sounds/ui.wav"; volume: 0.4 }

  function clamp(v, lo, hi) { return Math.max(lo, Math.min(hi, v)) }

  // ---- Board as flat array ----
  function makeBoard() {
    var b = []
    for (var i = 0; i < root.rows * root.cols; i++) b.push("")
    root.board = b
    root.boardVersion++
  }

  function getCell(r, c) {
    if (r < 0 || r >= root.rows || c < 0 || c >= root.cols) return "X"
    return root.board[r * root.cols + c]
  }

  function setCell(r, c, val) {
    if (r < 0 || r >= root.rows || c < 0 || c >= root.cols) return
    root.board[r * root.cols + c] = val
  }

  // ---- Bag randomizer ----
  function nextFromBag() {
    if (root.bag.length === 0) {
      root.bag = ["I","O","T","S","Z","J","L"]
      for (var i = root.bag.length - 1; i > 0; i--) {
        var j = Math.floor(Math.random() * (i + 1))
        var tmp = root.bag[i]; root.bag[i] = root.bag[j]; root.bag[j] = tmp
      }
    }
    return root.bag.pop()
  }

  function fillNextQueue() {
    while (root.nextQueue.length < 4) root.nextQueue.push(root.nextFromBag())
  }

  function popNext() {
    root.fillNextQueue()
    var t = root.nextQueue.shift()
    root.fillNextQueue()
    return t
  }

  // ---- Piece helpers ----
  function getCells(type, rot) { return root.shapes[type][rot % 4] }

  function pieceCells(type, rot, px, py) {
    var raw = getCells(type, rot)
    var cells = []
    for (var i = 0; i < raw.length; i++) cells.push([raw[i][0] + py, raw[i][1] + px])
    return cells
  }

  function fits(type, rot, px, py) {
    var cells = pieceCells(type, rot, px, py)
    for (var i = 0; i < cells.length; i++) {
      var r = cells[i][0], c = cells[i][1]
      if (r < 0 || r >= root.rows || c < 0 || c >= root.cols) return false
      if (root.board[r * root.cols + c] !== "") return false
    }
    return true
  }

  function spawnPiece(type) {
    root.curType = type
    root.curRot = 0
    var cells = getCells(type, 0)
    var minX = 99, maxX = -1
    for (var i = 0; i < cells.length; i++) {
      if (cells[i][1] < minX) minX = cells[i][1]
      if (cells[i][1] > maxX) maxX = cells[i][1]
    }
    var pw = maxX - minX + 1
    root.curX = Math.floor((root.cols - pw) / 2) - minX
    root.curY = type === "I" ? -1 : 0
    root.curCells = pieceCells(type, 0, root.curX, root.curY)
    root.locking = false
    root.lockTimer = 0
    root.dropTimer = 0
    if (!fits(type, 0, root.curX, root.curY)) {
      root.gameOver()
      return false
    }
    return true
  }

  function lockPiece() {
    var cells = root.curCells
    var t = root.curType

    // Check for line clears first
    var fullRows = []
    for (var r = 0; r < root.rows; r++) {
      var full = true
      for (var c = 0; c < root.cols; c++) {
        if (getCell(r, c) === "") { full = false; break }
      }
      if (full) fullRows.push(r)
    }

    if (fullRows.length > 0) {
      // Defer writing: store piece, start animation
      root.pendingCells = cells
      root.pendingType = t
      root.clearingRows = fullRows
      root.clearAnimTimer = 0
      // Particles
      for (var i = 0; i < fullRows.length; i++) {
        var row = fullRows[i]
        for (var c2 = 0; c2 < root.cols; c2++) {
          var ct = getCell(row, c2)
          if (ct !== "") root.burst(root.boardX + (c2 + 0.5) * root.cellSize, root.boardY + (row + 0.5) * root.cellSize, root.glowColors[ct], 4, 200)
        }
      }
      var n = fullRows.length
      if (n === 4) { sTetris.play(); root.burst(root.boardX + root.cols * root.cellSize / 2, root.boardY + root.rows * root.cellSize / 2, "#ffffff", 40, 500); root.burst(root.boardX + root.cols * root.cellSize / 2, root.boardY + root.rows * root.cellSize / 2, "#ffd54f", 30, 400) }
      else if (n === 3) sClear3.play()
      else if (n === 2) sClear2.play()
      else sClear1.play()
    } else {
      // No lines: write piece to board immediately, then spawn
      root.writePieceToBoard(cells, t)
      root.spawnPiece(root.popNext())
    }

    sLock.play()
    // Spark at center of locked piece
    var cx = 0, cy = 0, cnt = 0
    for (var j = 0; j < cells.length; j++) {
      if (cells[j][0] >= 0) { cx += root.boardX + (cells[j][1] + 0.5) * root.cellSize; cy += root.boardY + (cells[j][0] + 0.5) * root.cellSize; cnt++ }
    }
    if (cnt > 0) { cx /= cnt; cy /= cnt; root.spark(cx, cy, root.glowColors[t], 5) }
    root.holdUsed = false
  }

  function writePieceToBoard(cells, type) {
    for (var i = 0; i < cells.length; i++) {
      var r = cells[i][0], c = cells[i][1]
      if (r >= 0 && r < root.rows && c >= 0 && c < root.cols) {
        setCell(r, c, type)
      }
    }
    root.boardVersion++
  }

  function finishClear() {
    var fullRows = root.clearingRows
    // Remove full rows
    for (var i = fullRows.length - 1; i >= 0; i--) {
      root.board.splice(fullRows[i] * root.cols, root.cols)
    }
    // Add empty rows at top
    for (var j = 0; j < fullRows.length; j++) {
      var empty = []
      for (var c = 0; c < root.cols; c++) empty.push("")
      root.board.splice(0, 0, empty)
    }
    // Write the pending (locked) piece to the now-shifted board
    root.writePieceToBoard(root.pendingCells, root.pendingType)

    // Score
    var n = fullRows.length
    if (n === 1) root.score += 100 * root.level
    else if (n === 2) root.score += 300 * root.level
    else if (n === 3) root.score += 500 * root.level
    else if (n >= 4) root.score += 800 * root.level
    root.lines += n

    var newLevel = Math.floor(root.lines / 10) + 1
    if (newLevel > root.level) { root.level = newLevel; sLevelUp.play(); root.levelUpFx() }

    if (root.score > root.highScore) {
      root.highScore = root.score
      writeScoreProc.command = ["bash", "-c", "mkdir -p ~/.local/share/omarchy-tetris && echo " + root.score + " > ~/.local/share/omarchy-tetris/highscore"]
      writeScoreProc.running = true
    }

    root.clearingRows = []
    root.dropInterval = Math.max(0.05, 0.8 - (root.level - 1) * 0.07)
    root.spawnPiece(root.popNext())
  }

  // ---- Ghost ----
  function ghostY() {
    var gy = root.curY
    while (fits(root.curType, root.curRot, root.curX, gy + 1)) gy++
    return gy
  }

  // ---- Movement ----
  function moveLeft() {
    if (fits(root.curType, root.curRot, root.curX - 1, root.curY)) {
      root.curX--; root.curCells = pieceCells(root.curType, root.curRot, root.curX, root.curY); sMove.play()
      if (root.locking) root.lockTimer = 0; return true
    }
    return false
  }
  function moveRight() {
    if (fits(root.curType, root.curRot, root.curX + 1, root.curY)) {
      root.curX++; root.curCells = pieceCells(root.curType, root.curRot, root.curX, root.curY); sMove.play()
      if (root.locking) root.lockTimer = 0; return true
    }
    return false
  }
  function moveDown() {
    if (fits(root.curType, root.curRot, root.curX, root.curY + 1)) {
      root.curY++; root.curCells = pieceCells(root.curType, root.curRot, root.curX, root.curY); return true
    }
    return false
  }
  function rotate() {
    var newRot = (root.curRot + 1) % 4
    for (var i = 0; i < root.wallKicks.length; i++) {
      var dx = root.wallKicks[i][0], dy = root.wallKicks[i][1]
      if (fits(root.curType, newRot, root.curX + dx, root.curY + dy)) {
        root.curRot = newRot; root.curX += dx; root.curY += dy
        root.curCells = pieceCells(root.curType, root.curRot, root.curX, root.curY)
        sRotate.play(); if (root.locking) root.lockTimer = 0; return true
      }
    }
    return false
  }
  function hardDrop() {
    var dropped = 0
    while (fits(root.curType, root.curRot, root.curX, root.curY + 1)) { root.curY++; dropped++ }
    root.curCells = pieceCells(root.curType, root.curRot, root.curX, root.curY)
    root.score += dropped * 2
    var dt = root.curType, dc = root.curCells
    root.lockPiece()
    sHardDrop.play()
  }
  function doHold() {
    if (root.holdUsed) return
    root.holdUsed = true; sHold.play()
    var curSave = root.curType
    if (root.holdType !== "") root.spawnPiece(root.holdType)
    else root.spawnPiece(root.popNext())
    root.holdType = curSave
  }

  // ---- Particles ----
  function spawnParticle(x, y, vx, vy, gravity, life, size, color) {
    if (particleModel.count > 350) return
    particleModel.append({ px: x, py: y, vx: vx, vy: vy, gravity: gravity, drag: 0.984, life: life, age: 0, size: size, color: color })
  }
  function burst(x, y, color, count, power) {
    for (var i = 0; i < count; i++) {
      var ang = Math.random() * Math.PI * 2, sp = (40 + Math.random() * power) * (0.4 + Math.random() * 0.9)
      spawnParticle(x, y, Math.cos(ang) * sp, Math.sin(ang) * sp - power * 0.25, 600 + Math.random() * 500, 0.45 + Math.random() * 0.45, 3 + Math.random() * 5, color)
    }
  }
  function spark(x, y, color, count) {
    for (var i = 0; i < count; i++) {
      var ang = Math.random() * Math.PI * 2, sp = 30 + Math.random() * 90
      spawnParticle(x, y, Math.cos(ang) * sp, Math.sin(ang) * sp, 300, 0.25 + Math.random() * 0.2, 2 + Math.random() * 2.5, color)
    }
  }
  function levelUpFx() {
    for (var i = 0; i < 50; i++) {
      var colors = ["#ff5252","#ff9d2f","#ffd93d","#69e06e","#3db8ff","#7a5cff","#e040fb"]
      spawnParticle(Math.random() * root.width, -10 - Math.random() * 40, (Math.random() - 0.5) * 120, 100 + Math.random() * 200, 300, 1.0 + Math.random() * 0.5, 4 + Math.random() * 4, colors[Math.floor(Math.random() * colors.length)])
    }
  }
  function gameOverFx() {
    for (var i = 0; i < 60; i++) {
      spawnParticle(Math.random() * root.width, -20 - Math.random() * 100, (Math.random() - 0.5) * 60, 80 + Math.random() * 160, 400, 1.5 + Math.random() * 1.0, 3 + Math.random() * 5, "#ff5252")
    }
  }
  function stepParticles(dt) {
    for (var i = particleModel.count - 1; i >= 0; i--) {
      var it = particleModel.get(i); it.age += dt
      if (it.age >= it.life) { particleModel.remove(i); continue }
      it.vx *= Math.pow(it.drag, dt * 60)
      it.vy = it.vy * Math.pow(it.drag, dt * 60) + it.gravity * dt
      it.px += it.vx * dt; it.py += it.vy * dt
      particleModel.set(i, { px: it.px, py: it.py, vx: it.vx, vy: it.vy, gravity: it.gravity, drag: it.drag, life: it.life, age: it.age, size: it.size, color: it.color })
    }
  }

  // ---- Game flow ----
  function startTitle() { root.state = "title"; root.paused = false }
  function startGame() {
    root.score = 0; root.level = 1; root.lines = 0; root.holdType = ""; root.holdUsed = false
    root.bag = []; root.nextQueue = []; root.clearingRows = []; root.dropInterval = 0.8
    sUi.play(); root.makeBoard(); root.fillNextQueue(); root.state = "playing"
    root.spawnPiece(root.popNext())
  }
  function gameOver() {
    root.state = "gameover"; sGameOver.play(); root.gameOverFx()
    if (root.score > root.highScore) {
      root.highScore = root.score
      writeScoreProc.command = ["bash", "-c", "mkdir -p ~/.local/share/omarchy-tetris && echo " + root.score + " > ~/.local/share/omarchy-tetris/highscore"]
      writeScoreProc.running = true
    }
  }

  function layoutBoard() {
    var w = root.width, h = root.height
    if (w <= 0 || h <= 0) return
    var sideW = Math.min(w * 0.22, 200)
    root.cellSize = Math.floor(Math.min((w - sideW * 2) / root.cols, h * 0.88 / root.rows))
    root.cellSize = Math.max(root.cellSize, 16)
    root.boardX = (w - root.cols * root.cellSize) / 2
    root.boardY = (h - root.rows * root.cellSize) / 2 + h * 0.02
  }

  // ---- Tick ----
  function tick() {
    if (!root.active) return
    var dt = 0.016
    stepParticles(dt)
    if (root.paused || root.state !== "playing") return

    if (root.clearingRows.length > 0) {
      root.clearAnimTimer += dt
      if (root.clearAnimTimer >= root.clearAnimDuration) root.finishClear()
      return
    }

    if (root.dasDir !== 0) {
      root.dasTimer += dt
      if (root.dasTimer >= root.dasDelay) {
        var rt = root.dasTimer - root.dasDelay, reps = Math.floor(rt / root.dasRepeat)
        if (rt - reps * root.dasRepeat < dt) {
          if (root.dasDir === -1) root.moveLeft(); else if (root.dasDir === 1) root.moveRight()
        }
      }
    }

    root.dropTimer += dt
    var interval = root.keyDown ? Math.max(0.03, root.dropInterval * 0.1) : root.dropInterval
    if (root.dropTimer >= interval) {
      root.dropTimer = 0
      if (!root.moveDown()) {
        if (!root.locking) { root.locking = true; root.lockTimer = 0 }
      } else {
        root.locking = false
        if (root.keyDown) root.score += 1
      }
    }

    if (root.locking) {
      root.lockTimer += dt
      if (root.lockTimer >= root.lockDelay) {
        if (!fits(root.curType, root.curRot, root.curX, root.curY + 1)) root.lockPiece()
        else root.locking = false
      }
    }
  }

  // ---- Input ----
  function handleKey(event) {
    switch (event.key) {
      case Qt.Key_Escape: if (root.onExit) root.onExit(); event.accepted = true; break
      case Qt.Key_Space:
        if (root.state === "title" || root.state === "gameover") root.startGame()
        else if (root.state === "playing") root.hardDrop()
        event.accepted = true; break
      case Qt.Key_Return: case Qt.Key_Enter:
        if (root.state === "title" || root.state === "gameover") { root.startGame(); event.accepted = true }; break
      case Qt.Key_P: if (root.state === "playing") { root.paused = !root.paused; sUi.play(); event.accepted = true }; break
      case Qt.Key_R: if (root.state === "playing") { root.startGame(); event.accepted = true }; break
      case Qt.Key_Left: case Qt.Key_A:
        if (!root.keyLeft) { root.moveLeft(); root.dasDir = -1; root.dasTimer = 0 }
        root.keyLeft = true; event.accepted = true; break
      case Qt.Key_Right: case Qt.Key_D:
        if (!root.keyRight) { root.moveRight(); root.dasDir = 1; root.dasTimer = 0 }
        root.keyRight = true; event.accepted = true; break
      case Qt.Key_Down: case Qt.Key_S: root.keyDown = true; event.accepted = true; break
      case Qt.Key_Up: case Qt.Key_W: case Qt.Key_X:
        if (root.state === "playing") root.rotate(); event.accepted = true; break
      case Qt.Key_Z: case Qt.Key_Control:
        if (root.state === "playing") {
          root.curRot = (root.curRot + 3) % 4
          for (var i = 0; i < root.wallKicks.length; i++) {
            var dx = root.wallKicks[i][0], dy = root.wallKicks[i][1]
            if (fits(root.curType, root.curRot, root.curX + dx, root.curY + dy)) {
              root.curX += dx; root.curY += dy
              root.curCells = pieceCells(root.curType, root.curRot, root.curX, root.curY)
              sRotate.play(); if (root.locking) root.lockTimer = 0; break
            }
          }
        }
        event.accepted = true; break
      case Qt.Key_C: case Qt.Key_Shift:
        if (root.state === "playing") root.doHold(); event.accepted = true; break
    }
  }
  function handleKeyUp(event) {
    switch (event.key) {
      case Qt.Key_Left: case Qt.Key_A: root.keyLeft = false; if (root.dasDir === -1) { root.dasDir = root.keyRight ? 1 : 0; root.dasTimer = 0 }; event.accepted = true; break
      case Qt.Key_Right: case Qt.Key_D: root.keyRight = false; if (root.dasDir === 1) { root.dasDir = root.keyLeft ? -1 : 0; root.dasTimer = 0 }; event.accepted = true; break
      case Qt.Key_Down: case Qt.Key_S: root.keyDown = false; event.accepted = true; break
    }
  }
  function handleClick() { if (root.state === "title" || root.state === "gameover") root.startGame() }

  function debug() {
    return JSON.stringify({ state: root.state, score: root.score, level: root.level, lines: root.lines, curType: root.curType, curX: root.curX, curY: root.curY, holdType: root.holdType, next: root.nextQueue.join(","), particles: particleModel.count, paused: root.paused, active: root.active, clearing: root.clearingRows.length, bv: root.boardVersion })
  }

  Process { id: readScoreProc; command: ["bash", "-c", "cat ~/.local/share/omarchy-tetris/highscore 2>/dev/null || echo 0"]; stdout: StdioCollector { onStreamFinished: root.highScore = parseInt(String(text || "0").trim()) || 0 } }
  Process { id: writeScoreProc; command: ["bash", "-c", "true"] }

  Timer { id: gameTimer; interval: 16; repeat: true; running: root.active; onTriggered: root.tick() }

  onActiveChanged: {
    if (root.active) { root.startTitle(); root.layoutBoard(); keyCatcher.forceActiveFocus(); readScoreProc.running = true }
    else { root.paused = false; root.keyLeft = false; root.keyRight = false; root.keyDown = false; root.dasDir = 0 }
  }
  onWidthChanged: if (root.active) root.layoutBoard()
  onHeightChanged: if (root.active) root.layoutBoard()

  // ================================================================ VISUALS
  Rectangle {
    anchors.fill: parent
    opacity: 0.97
    gradient: Gradient {
      GradientStop { position: 0.0; color: "#0a0a1a" }
      GradientStop { position: 0.5; color: "#0d1025" }
      GradientStop { position: 1.0; color: "#050510" }
    }
  }

  Canvas {
    id: starsCanvas; anchors.fill: parent
    onPaint: {
      var ctx = getContext("2d"); ctx.clearRect(0, 0, width, height)
      for (var i = 0; i < 70; i++) { var x = Math.random() * width, y = Math.random() * height, r = 0.5 + Math.random() * 1.2; ctx.globalAlpha = 0.2 + Math.random() * 0.5; ctx.fillStyle = "#c8d8ff"; ctx.beginPath(); ctx.arc(x, y, r, 0, Math.PI * 2); ctx.fill() }
    }
  }

  Canvas {
    id: gridCanvas; anchors.fill: parent
    onPaint: {
      var ctx = getContext("2d"); ctx.clearRect(0, 0, width, height)
      if (root.cellSize <= 0) return
      var bx = root.boardX, by = root.boardY, cs = root.cellSize, bw = root.cols * cs, bh = root.rows * cs
      ctx.fillStyle = "rgba(5, 8, 20, 0.85)"; ctx.fillRect(bx, by, bw, bh)
      ctx.strokeStyle = "rgba(40, 50, 80, 0.3)"; ctx.lineWidth = 1
      for (var c = 0; c <= root.cols; c++) { ctx.beginPath(); ctx.moveTo(bx + c * cs, by); ctx.lineTo(bx + c * cs, by + bh); ctx.stroke() }
      for (var r = 0; r <= root.rows; r++) { ctx.beginPath(); ctx.moveTo(bx, by + r * cs); ctx.lineTo(bx + bw, by + r * cs); ctx.stroke() }
      ctx.strokeStyle = "rgba(80, 120, 200, 0.4)"; ctx.lineWidth = 2; ctx.strokeRect(bx - 1, by - 1, bw + 2, bh + 2)
    }
  }

  // Board + current piece canvas -- repaints every frame via gameTimer
  Canvas {
    id: boardCanvas; anchors.fill: parent
    property int lastVersion: -1
    onPaint: {
      var ctx = getContext("2d"); ctx.clearRect(0, 0, width, height)
      if (root.cellSize <= 0) return
      if (root.state !== "playing" && root.state !== "gameover") return
      var cs = root.cellSize, bv = root.boardVersion

      // Draw placed blocks
      for (var r = 0; r < root.rows; r++) {
        for (var c = 0; c < root.cols; c++) {
          var t = getCell(r, c)
          if (t === "") continue
          // During clear animation, skip cells in clearing rows (they'll flash)
          if (root.clearingRows.indexOf(r) >= 0) continue
          var x = root.boardX + c * cs, y = root.boardY + r * cs, colors = root.pieceColors[t]
          var grad = ctx.createLinearGradient(x, y, x, y + cs); grad.addColorStop(0, colors[0]); grad.addColorStop(1, colors[1])
          ctx.fillStyle = grad; ctx.fillRect(x + 1, y + 1, cs - 2, cs - 2)
          ctx.fillStyle = "rgba(255,255,255,0.25)"; ctx.fillRect(x + 1, y + 1, cs - 2, cs * 0.3)
          ctx.strokeStyle = "rgba(0,0,0,0.4)"; ctx.lineWidth = 1; ctx.strokeRect(x + 0.5, y + 0.5, cs - 1, cs - 1)
        }
      }

      // Line clear flash
      if (root.clearingRows.length > 0) {
        var progress = root.clearAnimTimer / root.clearAnimDuration
        var flashAlpha = Math.sin(progress * Math.PI) * 0.7
        ctx.fillStyle = "rgba(255,255,255," + flashAlpha + ")"
        for (var i = 0; i < root.clearingRows.length; i++) ctx.fillRect(root.boardX, root.boardY + root.clearingRows[i] * cs, root.cols * cs, cs)
      }

      // Ghost piece
      if (root.state === "playing" && root.clearingRows.length === 0 && root.curType !== "") {
        var gy = root.ghostY()
        if (gy !== root.curY) {
          var gCells = pieceCells(root.curType, root.curRot, root.curX, gy)
          var gc = root.pieceColors[root.curType]
          ctx.globalAlpha = 0.18
          for (var gi = 0; gi < gCells.length; gi++) {
            if (gCells[gi][0] < 0) continue
            var gx = root.boardX + gCells[gi][1] * cs, gyy = root.boardY + gCells[gi][0] * cs
            ctx.fillStyle = gc[0]; ctx.fillRect(gx + 1, gyy + 1, cs - 2, cs - 2)
            ctx.strokeStyle = gc[0]; ctx.lineWidth = 1; ctx.strokeRect(gx + 0.5, gyy + 0.5, cs - 1, cs - 1)
          }
          ctx.globalAlpha = 1.0
        }

        // Current piece
        var cc = root.pieceColors[root.curType]
        for (var ci = 0; ci < root.curCells.length; ci++) {
          var pr = root.curCells[ci][0], pc = root.curCells[ci][1]
          if (pr < 0) continue
          var px = root.boardX + pc * cs, py = root.boardY + pr * cs
          var cgrad = ctx.createLinearGradient(px, py, px, py + cs); cgrad.addColorStop(0, cc[0]); cgrad.addColorStop(1, cc[1])
          ctx.fillStyle = cgrad; ctx.fillRect(px + 1, py + 1, cs - 2, cs - 2)
          ctx.fillStyle = "rgba(255,255,255,0.3)"; ctx.fillRect(px + 1, py + 1, cs - 2, cs * 0.3)
          ctx.strokeStyle = "rgba(0,0,0,0.4)"; ctx.lineWidth = 1; ctx.strokeRect(px + 0.5, py + 0.5, cs - 1, cs - 1)
        }
      }
    }
  }

  // Force boardCanvas repaint every frame
  Connections {
    target: root
    function onBoardVersionChanged() { boardCanvas.requestPaint() }
  }
  // Also repaint periodically (catches everything)
  Timer { interval: 16; running: root.active; onTriggered: boardCanvas.requestPaint() }

  Repeater { model: particleModel; delegate: particleDelegate }

  // HUD: Hold
  Column {
    anchors.right: gridCanvas.left; anchors.rightMargin: Math.max(12, Math.round(root.width * 0.02))
    anchors.top: gridCanvas.top; spacing: 6
    visible: root.state === "playing" || root.state === "gameover"
    PixelText { text: "HOLD"; pixelScale: 2; pixelColor: "#7a9cc2" }
    Rectangle {
      width: Math.max(80, root.cellSize * 4.5); height: Math.max(60, root.cellSize * 3.5); radius: 6
      color: Qt.rgba(10/255, 15/255, 30/255, 0.7); border.color: Qt.rgba(60/255, 80/255, 120/255, 0.4); border.width: 1
      Canvas {
        anchors.fill: parent; visible: root.holdType !== ""
        onPaint: {
          var ctx = getContext("2d"); ctx.clearRect(0, 0, width, height)
          if (root.holdType === "") return
          var cs = Math.min(width / 4.5, height / 3.5), colors = root.pieceColors[root.holdType], cells = getCells(root.holdType, 0)
          var minX = 99, maxX = -1, minY = 99, maxY = -1
          for (var i = 0; i < cells.length; i++) { if (cells[i][1] < minX) minX = cells[i][1]; if (cells[i][1] > maxX) maxX = cells[i][1]; if (cells[i][0] < minY) minY = cells[i][0]; if (cells[i][0] > maxY) maxY = cells[i][0] }
          var ox = (width - (maxX - minX + 1) * cs) / 2 - minX * cs, oy = (height - (maxY - minY + 1) * cs) / 2 - minY * cs
          for (var j = 0; j < cells.length; j++) {
            var x = ox + cells[j][1] * cs, y = oy + cells[j][0] * cs
            var g = ctx.createLinearGradient(x, y, x, y + cs); g.addColorStop(0, colors[0]); g.addColorStop(1, colors[1])
            ctx.fillStyle = g; ctx.fillRect(x + 1, y + 1, cs - 2, cs - 2)
            ctx.fillStyle = "rgba(255,255,255,0.25)"; ctx.fillRect(x + 1, y + 1, cs - 2, cs * 0.3)
          }
        }
      }
    }
    PixelText { text: "C / SHIFT"; pixelScale: 1; pixelColor: "#4a5a7a" }
  }

  // HUD: Next
  Column {
    anchors.left: gridCanvas.right; anchors.leftMargin: Math.max(12, Math.round(root.width * 0.02))
    anchors.top: gridCanvas.top; spacing: 6
    visible: root.state === "playing" || root.state === "gameover"
    PixelText { text: "NEXT"; pixelScale: 2; pixelColor: "#7a9cc2" }
    Repeater {
      model: Math.min(4, root.nextQueue.length)
      delegate: Rectangle {
        required property int index
        width: Math.max(80, root.cellSize * 4.5); height: Math.max(50, root.cellSize * 3); radius: 6
        color: Qt.rgba(10/255, 15/255, 30/255, 0.7); border.color: Qt.rgba(60/255, 80/255, 120/255, 0.3); border.width: 1
        opacity: 1.0 - index * 0.2
        Canvas {
          anchors.fill: parent
          onPaint: {
            var ctx = getContext("2d"); ctx.clearRect(0, 0, width, height)
            var t = root.nextQueue[parent.index]; if (!t) return
            var cs = Math.min(width / 4.5, height / 3), colors = root.pieceColors[t], cells = getCells(t, 0)
            var minX = 99, maxX = -1, minY = 99, maxY = -1
            for (var i = 0; i < cells.length; i++) { if (cells[i][1] < minX) minX = cells[i][1]; if (cells[i][1] > maxX) maxX = cells[i][1]; if (cells[i][0] < minY) minY = cells[i][0]; if (cells[i][0] > maxY) maxY = cells[i][0] }
            var ox = (width - (maxX - minX + 1) * cs) / 2 - minX * cs, oy = (height - (maxY - minY + 1) * cs) / 2 - minY * cs
            for (var j = 0; j < cells.length; j++) {
              var x = ox + cells[j][1] * cs, y = oy + cells[j][0] * cs
              var g = ctx.createLinearGradient(x, y, x, y + cs); g.addColorStop(0, colors[0]); g.addColorStop(1, colors[1])
              ctx.fillStyle = g; ctx.fillRect(x + 1, y + 1, cs - 2, cs - 2)
              ctx.fillStyle = "rgba(255,255,255,0.25)"; ctx.fillRect(x + 1, y + 1, cs - 2, cs * 0.3)
            }
          }
        }
      }
    }
  }

  // HUD: Score
  Column {
    anchors.top: parent.top; anchors.topMargin: Math.round(parent.height * 0.02); anchors.horizontalCenter: parent.horizontalCenter; spacing: 4
    visible: root.state !== "title"
    PixelText { anchors.horizontalCenter: parent.horizontalCenter; text: "SCORE"; pixelScale: 2; pixelColor: "#6fa8dc" }
    PixelText { anchors.horizontalCenter: parent.horizontalCenter; text: ("0000000" + root.score).slice(-7); pixelScale: 4; pixelColor: "#ffffff" }
    Row { anchors.horizontalCenter: parent.horizontalCenter; spacing: Math.round(parent.width * 0.06)
      PixelText { text: "LV " + root.level; pixelScale: 2; pixelColor: "#9ff3ff" }
      PixelText { text: "LINES " + root.lines; pixelScale: 2; pixelColor: "#9ff3ff" }
    }
  }
  PixelText { anchors.top: parent.top; anchors.topMargin: Math.round(parent.height * 0.02); anchors.right: parent.right; anchors.rightMargin: Math.round(parent.width * 0.03); text: "HI " + ("0000000" + root.highScore).slice(-7); pixelScale: 2; pixelColor: "#ffd54f"; visible: root.state !== "title" }

  // Overlays
  Rectangle { anchors.fill: parent; color: "#04070f"; opacity: root.state === "title" || root.state === "gameover" || root.paused ? 0.86 : 0; Behavior on opacity { NumberAnimation { duration: 220 } } }

  Column {
    id: titleCol; anchors.centerIn: parent; spacing: Math.max(10, Math.round(parent.height * 0.035))
    visible: root.state === "title" && !root.paused; opacity: root.state === "title" ? 1 : 0
    Behavior on opacity { NumberAnimation { duration: 300 } }
    PixelText { anchors.horizontalCenter: parent.horizontalCenter; text: "OMARCHY"; pixelScale: 7; pixelColor: "#2ec4ff" }
    PixelText { anchors.horizontalCenter: parent.horizontalCenter; text: "TETRIS"; pixelScale: 7; pixelColor: "#ffffff" }
    PixelText { anchors.horizontalCenter: parent.horizontalCenter; text: "STACK. CLEAR. SURVIVE."; pixelScale: 2; pixelColor: "#9ff3ff" }
    Row { anchors.horizontalCenter: parent.horizontalCenter; spacing: 8
      Repeater { model: ["I","O","T","S","Z","J","L"]
        Rectangle { required property string modelData; width: 20; height: 20; radius: 3; color: root.pieceColors[modelData][0]; border.color: root.pieceColors[modelData][1]; border.width: 1 }
      }
    }
    PixelText { anchors.horizontalCenter: parent.horizontalCenter; text: "MOVE: ARROWS / WASD   ROTATE: UP / X   HARD DROP: SPACE"; pixelScale: 2; pixelColor: "#7a9cc2" }
    PixelText { anchors.horizontalCenter: parent.horizontalCenter; text: "HOLD: C / SHIFT   PAUSE: P   RESTART: R   EXIT: ESC"; pixelScale: 2; pixelColor: "#7a9cc2" }
    PixelText { anchors.horizontalCenter: parent.horizontalCenter; text: "PRESS SPACE OR CLICK TO PLAY"; pixelScale: 3; pixelColor: "#ffd54f" }
  }

  PixelText { anchors.centerIn: parent; text: "PAUSED"; pixelScale: 6; pixelColor: "#ffffff"; visible: root.paused }

  Column {
    id: gameOverCol; anchors.centerIn: parent; spacing: Math.max(10, Math.round(parent.height * 0.03)); visible: root.state === "gameover"
    PixelText { anchors.horizontalCenter: parent.horizontalCenter; text: "GAME OVER"; pixelScale: 6; pixelColor: "#ff5e7d" }
    PixelText { anchors.horizontalCenter: parent.horizontalCenter; text: "FINAL SCORE " + ("0000000" + root.score).slice(-7); pixelScale: 3; pixelColor: "#ffffff" }
    PixelText { anchors.horizontalCenter: parent.horizontalCenter; text: "LEVEL " + root.level + "  /  " + root.lines + " LINES"; pixelScale: 2; pixelColor: "#9ff3ff" }
    PixelText { anchors.horizontalCenter: parent.horizontalCenter; text: "HI " + ("0000000" + root.highScore).slice(-7); pixelScale: 2; pixelColor: "#ffd54f" }
    PixelText { anchors.horizontalCenter: parent.horizontalCenter; text: "SPACE OR CLICK FOR MENU"; pixelScale: 2; pixelColor: "#7a9cc2" }
  }

  Item { id: keyCatcher; anchors.fill: parent; focus: true; Keys.priority: Keys.BeforeItem
    Keys.onPressed: function(event) { root.keyFocus = activeFocus; root.lastKey = event.key; root.handleKey(event) }
    Keys.onReleased: function(event) { root.handleKeyUp(event) }
  }
  MouseArea { anchors.fill: parent; acceptedButtons: Qt.LeftButton | Qt.RightButton
    onPressed: function(mouse) { if (mouse.button === Qt.RightButton) { if (root.onExit) root.onExit(); return }; root.handleClick() }
    onDoubleClicked: function(mouse) { if (mouse.button === Qt.RightButton && root.onExit) root.onExit() }
  }

  Component.onCompleted: root.makeBoard()
}
