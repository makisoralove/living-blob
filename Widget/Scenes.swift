//
//  Scenes.swift
//  Generated from the recorded frames in Loops/<scene>/NN.jpg
//

struct SceneInfo {
    let count: Int
    let secs: Double

    init(_ count: Int, _ secs: Double) {
        self.count = count
        self.secs = secs
    }
}

enum Scenes {
    /// Frames per scene and seconds per frame (each scene is a seamless-ish loop).
    static let info: [String: SceneInfo] = [
        "angry": SceneInfo(10, 0.080),
        "camo": SceneInfo(4, 0.250),
        "catch": SceneInfo(8, 0.150),
        "drink": SceneInfo(8, 0.150),
        "eat": SceneInfo(8, 0.150),
        "fishing": SceneInfo(8, 0.150),
        "hold": SceneInfo(6, 0.170),
        "hold_cheese": SceneInfo(6, 0.170),
        "idle": SceneInfo(9, 0.300),
        "idle_l": SceneInfo(9, 0.300),
        "joy": SceneInfo(10, 0.090),
        "laugh": SceneInfo(12, 0.090),
        "miffed": SceneInfo(8, 0.250),
        "mirror": SceneInfo(8, 0.150),
        "push": SceneInfo(8, 0.150),
        "reach": SceneInfo(16, 0.110),
        "slip": SceneInfo(10, 0.100),
        "spray": SceneInfo(8, 0.120),
        "stretch": SceneInfo(4, 0.200),
        "tent": SceneInfo(8, 0.150),
        "think": SceneInfo(4, 0.250),
        "think2": SceneInfo(4, 0.250),
        "toss": SceneInfo(6, 0.100),
        "wave": SceneInfo(7, 0.099),
        "yawn": SceneInfo(11, 0.150),
    ]
}
