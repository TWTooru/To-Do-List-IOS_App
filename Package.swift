// swift-tools-version: 6.0
import PackageDescription

let package = Package(
    name: "ToDoListApp",
    platforms: [
        .iOS(.v17),
        .macOS(.v14)
    ],
    products: [
        .library(
            name: "ToDoListCore",
            targets: ["ToDoListCore"]
        )
    ],
    targets: [
        .target(
            name: "ToDoListCore"
        ),
        .testTarget(
            name: "ToDoListCoreTests",
            dependencies: ["ToDoListCore"]
        )
    ]
)
