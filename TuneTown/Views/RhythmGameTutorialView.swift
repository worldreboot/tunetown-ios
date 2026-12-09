import SwiftUI

struct RhythmGameTutorialView: View {
    let onDismiss: () -> Void
    
    var body: some View {
        ZStack {
            // Dimmed background
            Color.black.opacity(0.8)
                .ignoresSafeArea()
                .onTapGesture {
                    onDismiss()
                }
            
            // Tutorial card
            VStack(spacing: 24) {
                // Title
                Text("How to Play")
                    .font(.title)
                    .fontWeight(.bold)
                    .foregroundColor(.white)
                
                // Tutorial content
                ScrollView {
                    VStack(alignment: .leading, spacing: 20) {
                        // Objective
                        TutorialSection(
                            icon: "dollarsign.circle.fill",
                            iconColor: Color(red: 1.0, green: 0.84, blue: 0.0),
                            title: "Earn Coins",
                            description: "Complete songs to fill your artist goal. Better runs fill it faster."
                        )
                        
                        // Tap notes
                        TutorialSection(
                            icon: "hand.tap.fill",
                            iconColor: .blue,
                            title: "Tap Notes",
                            description: "Tap notes as they reach the bottom of the lane. Hit them at the right time for better accuracy!"
                        )
                        
                        // The app's existing chart contract has four lanes.
                        TutorialSection(
                            icon: "hand.tap",
                            iconColor: .green,
                            title: "Four Lanes",
                            description: "Tap the matching lane when a note reaches the Perfect line. Use two fingers for notes arriving together."
                        )
                        
                        // Hold notes
                        TutorialSection(
                            icon: "hand.draw.fill",
                            iconColor: .purple,
                            title: "Hold Notes",
                            description: "Hold down and keep your finger on the screen for the entire duration of hold notes."
                        )
                        
                        // Accuracy
                        TutorialSection(
                            icon: "target",
                            iconColor: .yellow,
                            title: "Accuracy Matters",
                            description: "Perfect hits earn more coins! Try to hit notes as accurately as possible for maximum rewards."
                        )
                    }
                    .padding(.horizontal, 8)
                }
                
                // Dismiss button
                Button(action: onDismiss) {
                    Text("Got it!")
                        .font(.headline)
                        .foregroundColor(.white)
                        .frame(maxWidth: .infinity)
                        .padding()
                        .background(
                            LinearGradient(
                                gradient: Gradient(colors: [
                                    Color(red: 127/255, green: 108/255, blue: 255/255),
                                    Color(red: 155/255, green: 66/255, blue: 180/255)
                                ]),
                                startPoint: .leading,
                                endPoint: .trailing
                            )
                        )
                        .cornerRadius(12)
                }
            }
            .padding(24)
            .background(
                RoundedRectangle(cornerRadius: 20)
                    .fill(Color(red: 0.1, green: 0.1, blue: 0.15))
                    .shadow(color: Color(red: 127/255, green: 108/255, blue: 255/255).opacity(0.3), radius: 20, x: 0, y: 10)
            )
            .padding(.horizontal, 40)
            .frame(maxHeight: UIScreen.main.bounds.height * 0.75)
        }
    }
}

struct TutorialSection: View {
    let icon: String
    let iconColor: Color
    let title: String
    let description: String
    
    var body: some View {
        HStack(alignment: .top, spacing: 16) {
            // Icon
            Image(systemName: icon)
                .font(.system(size: 32))
                .foregroundColor(iconColor)
                .frame(width: 50, height: 50)
                .background(iconColor.opacity(0.2))
                .clipShape(Circle())
            
            // Text content
            VStack(alignment: .leading, spacing: 4) {
                Text(title)
                    .font(.headline)
                    .foregroundColor(.white)
                
                Text(description)
                    .font(.subheadline)
                    .foregroundColor(.gray)
                    .fixedSize(horizontal: false, vertical: true)
            }
            
            Spacer()
        }
    }
}

#Preview {
    RhythmGameTutorialView(onDismiss: {})
}
