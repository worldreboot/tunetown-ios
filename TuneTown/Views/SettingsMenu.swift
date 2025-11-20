import SwiftUI

struct SettingsMenu: View {
    var onClose: () -> Void
    
    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            // Header
            HStack {
                Text("Settings")
                    .font(.system(size: 24, weight: .bold))
                    .foregroundColor(.white)
                
                Spacer()
                
                Button(action: onClose) {
                    Image(systemName: "xmark")
                        .font(.system(size: 20))
                        .foregroundColor(.white)
                        .padding(8)
                }
            }
            .padding(.horizontal, 24)
            .padding(.top, 24)
            .padding(.bottom, 20)
            
            Divider()
                .background(Color.gray.opacity(0.3))
            
            ScrollView {
                VStack(alignment: .leading, spacing: 0) {
                    SettingsMenuItem(icon: "person.circle", title: "Edit Profile", action: {})
                    SettingsMenuItem(icon: "bell", title: "Notifications", action: {})
                    SettingsMenuItem(icon: "lock", title: "Privacy", action: {})
                    SettingsMenuItem(icon: "questionmark.circle", title: "Help & Support", action: {})
                    SettingsMenuItem(icon: "info.circle", title: "About", action: {})
                    
                    Divider()
                        .background(Color.gray.opacity(0.3))
                        .padding(.vertical, 8)
                    
                    SettingsMenuItem(icon: "rectangle.portrait.and.arrow.right", title: "Sign Out", action: {
                        // Handle sign out
                    }, isDestructive: true)
                }
            }
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
        .background(Color(red: 26/255, green: 26/255, blue: 26/255))
    }
}

struct SettingsMenuItem: View {
    let icon: String
    let title: String
    let action: () -> Void
    var isDestructive: Bool = false
    
    var body: some View {
        Button(action: action) {
            HStack(spacing: 16) {
                Image(systemName: icon)
                    .font(.system(size: 20))
                    .foregroundColor(isDestructive ? .red : .white)
                    .frame(width: 24)
                
                Text(title)
                    .font(.system(size: 16))
                    .foregroundColor(isDestructive ? .red : .white)
                
                Spacer()
                
                Image(systemName: "chevron.right")
                    .font(.system(size: 14))
                    .foregroundColor(.gray)
            }
            .padding(.horizontal, 24)
            .padding(.vertical, 16)
        }
        .background(Color.clear)
        
        Divider()
            .background(Color.gray.opacity(0.1))
            .padding(.leading, 64)
    }
}

#Preview {
    SettingsMenu(onClose: {})
        .previewLayout(.sizeThatFits)
}

