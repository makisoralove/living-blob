//
//  Scenes.swift
//  Generated from the recorded frames in Loops/<scene>/NN.jpg (about 12 frames per second).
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
    static let info: [String: SceneInfo] = [
        "angry": SceneInfo(9, 0.085),
        "camo": SceneInfo(12, 0.083),
        "catch": SceneInfo(14, 0.086),
        "drink": SceneInfo(14, 0.086),
        "eat": SceneInfo(14, 0.086),
        "fishing": SceneInfo(14, 0.086),
        "hold": SceneInfo(12, 0.085),
        "hold_cheese": SceneInfo(12, 0.085),
        "idle": SceneInfo(24, 0.112),
        "idle_l": SceneInfo(24, 0.112),
        "joy": SceneInfo(11, 0.085),
        "laugh": SceneInfo(13, 0.083),
        "miffed": SceneInfo(24, 0.083),
        "mirror": SceneInfo(14, 0.086),
        "push": SceneInfo(14, 0.086),
        "reach": SceneInfo(21, 0.085),
        "slip": SceneInfo(12, 0.083),
        "spray": SceneInfo(11, 0.087),
        "stretch": SceneInfo(9, 0.089),
        "tent": SceneInfo(14, 0.086),
        "think": SceneInfo(12, 0.083),
        "think2": SceneInfo(12, 0.083),
        "toss": SceneInfo(7, 0.086),
        "wave": SceneInfo(8, 0.087),
        "yawn": SceneInfo(19, 0.087),
    ]
}
