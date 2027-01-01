import "../den"

// Words of another size than usual, as large as they look in the letters of the instruments.
Words {
    id: root
    property int px: 11
    font.pixelSize: Look.sized ? Look.sized(px, root.letters) : px
}
