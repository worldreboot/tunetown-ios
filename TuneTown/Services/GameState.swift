import Foundation
import Combine

/// Simple singleton to track game state for notification suppression
class GameState: ObservableObject {
    static let shared = GameState()
    
    @Published private(set) var isPlaying = false
    
    private init() {}
    
    func setPlaying(_ playing: Bool) {
        DispatchQueue.main.async {
            self.isPlaying = playing
        }
    }
}
