import QtQuick
import "../services"

// A theme's wallpaper at the picker's size. Two with the same theme share one
// decoded image, as long as they ask for it in exactly the same way.
Image {
    required property var theme

    source: "file://" + theme.wallpaper
    // Decode at thumbnail size: these are full 4K images.
    sourceSize.width: Theme.thumbWidth * Screen.devicePixelRatio
    fillMode: Image.PreserveAspectCrop
    asynchronous: true
}
