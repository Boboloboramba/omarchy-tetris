import QtQuick

Rectangle {
  id: root

  property real px: 0
  property real py: 0
  property real vx: 0
  property real vy: 0
  property real gravity: 900
  property real drag: 0.985
  property real life: 0.7
  property real age: 0
  property real size: 6
  property real fade: 0.55

  x: px - width / 2
  y: py - height / 2
  width: size
  height: size
  radius: size / 2
  color: "#ffffff"
  opacity: Math.max(0, 1 - (age / life) * fade)
}
