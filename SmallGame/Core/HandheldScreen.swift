import SpriteKit
import SwiftUI

/// The handheld secret: everything in fat pixels and four greens, the tones
/// between them dithered.
enum HandheldScreen {
    /// A pixel's side in points.
    static let pixel: CGFloat = 1.5

    static let darkest = Color(red: 0.09, green: 0.17, blue: 0.11)
    static let dark = Color(red: 0.21, green: 0.36, blue: 0.2)
    static let lightest = Color(red: 0.79, green: 0.85, blue: 0.48)

    /// Turns the screen on or off for `scene`. A Board3D draws nothing inside
    /// a scene with a shader, so its games get `handheldTint` instead.
    static func set(_ isOn: Bool, in scene: SKScene) {
        scene.shader = isOn ? shader(for: scene.size) : nil
        scene.shouldEnableEffects = isOn
    }

    /// The grid is written into the source: a scene's shader gets no uniforms.
    private static func shader(for size: CGSize) -> SKShader {
        SKShader(source: """
        float bayer2(vec2 a) {
            a = floor(a);
            return fract(a.x / 2.0 + a.y * a.y * 0.75);
        }
        void main() {
            vec2 grid = vec2(\(Float(size.width / pixel)), \(Float(size.height / pixel)));
            vec2 cell = floor(v_tex_coord * grid);
            vec3 color = texture2D(u_texture, (cell + 0.5) / grid).rgb;
            float light = dot(color, vec3(0.299, 0.587, 0.114));
            float grain = bayer2(cell * 0.5) * 0.25 + bayer2(cell);
            float tone = clamp(floor(light * 3.0 + (grain - 0.47) * 0.6 + 0.5), 0.0, 3.0);
            vec3 paint = vec3(0.09, 0.17, 0.11);
            if (tone > 0.5) { paint = vec3(0.21, 0.36, 0.20); }
            if (tone > 1.5) { paint = vec3(0.50, 0.63, 0.25); }
            if (tone > 2.5) { paint = vec3(0.79, 0.85, 0.48); }
            gl_FragColor = vec4(paint, 1.0);
        }
        """)
    }
}

extension View {
    func handheldTint(_ isOn: Bool) -> some View {
        grayscale(isOn ? 1 : 0)
            .contrast(isOn ? 1.25 : 1)
            .colorMultiply(isOn ? HandheldScreen.lightest : .white)
            .overlay {
                if isOn { HandheldScreen.darkest.blendMode(.lighten).allowsHitTesting(false) }
            }
    }
}
