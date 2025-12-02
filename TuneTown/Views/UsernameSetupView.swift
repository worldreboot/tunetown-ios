import SwiftUI
import Supabase

struct UsernameSetupView: View {
    @Binding var isPresented: Bool
    let onSuccess: () -> Void
    
    @State private var username: String = ""
    @State private var errorMessage: String?
    @State private var isLoading: Bool = false
    
    private func isValidUsername(_ username: String) -> Bool {
        // 3-30 chars, letters, numbers, underscores only
        let pattern = "^[a-zA-Z0-9_]{3,30}$"
        let regex = try? NSRegularExpression(pattern: pattern)
        let range = NSRange(location: 0, length: username.utf16.count)
        return regex?.firstMatch(in: username, options: [], range: range) != nil
    }
    
    var body: some View {
        ZStack {
            Color.black.ignoresSafeArea()
            
            VStack(spacing: 0) {
                // Header Section
                VStack(spacing: 16) {
                    Image(systemName: "person.circle.fill")
                        .font(.system(size: 80))
                        .foregroundColor(.white)
                        .shadow(color: Color(red: 127/255, green: 108/255, blue: 255/255).opacity(0.3), radius: 12, x: 0, y: 4)
                    
                    Text("Choose a Username")
                        .font(.system(size: 32, weight: .bold))
                        .foregroundColor(.white)
                        .multilineTextAlignment(.center)
                        .shadow(color: Color(red: 127/255, green: 108/255, blue: 255/255).opacity(0.3), radius: 8, x: 0, y: 2)
                    
                    Text("Pick a unique username to personalize your profile. You can only use letters, numbers, and underscores.")
                        .font(.system(size: 16))
                        .foregroundColor(.white.opacity(0.8))
                        .multilineTextAlignment(.center)
                        .padding(.horizontal, 20)
                }
                .padding(.top, 60)
                .padding(.bottom, 40)
                
                // Input Section
                VStack(spacing: 20) {
                    // Username Input
                    HStack(spacing: 12) {
                        Image(systemName: "at")
                            .foregroundColor(.white.opacity(0.6))
                            .font(.system(size: 20))
                            .padding(.leading, 20)
                        
                        TextField("DrizzyBrat", text: $username)
                            .textInputAutocapitalization(.never)
                            .autocorrectionDisabled()
                            .foregroundColor(.white)
                            .font(.system(size: 18))
                            .onChange(of: username) { newValue in
                                if !newValue.isEmpty && !isValidUsername(newValue) {
                                    errorMessage = "3-30 chars, letters, numbers, underscores only."
                                } else {
                                    errorMessage = nil
                                }
                            }
                            .disabled(isLoading)
                    }
                    .padding(.vertical, 16)
                    .background(
                        RoundedRectangle(cornerRadius: 24)
                            .fill(Color.white.opacity(0.1))
                            .overlay(
                                RoundedRectangle(cornerRadius: 24)
                                    .stroke(Color(red: 127/255, green: 108/255, blue: 255/255).opacity(0.3), lineWidth: 1.5)
                            )
                    )
                    .padding(.horizontal, 24)
                    
                    // Error Message
                    if let error = errorMessage {
                        HStack(spacing: 8) {
                            Image(systemName: "exclamationmark.triangle.fill")
                                .foregroundColor(Color(red: 255/255, green: 107/255, blue: 107/255))
                                .font(.system(size: 16))
                            Text(error)
                                .font(.system(size: 14))
                                .foregroundColor(Color(red: 255/255, green: 107/255, blue: 107/255))
                        }
                        .padding(.horizontal, 24)
                    }
                    
                    // Submit Button
                    Button(action: handleSubmit) {
                        HStack(spacing: 8) {
                            if isLoading {
                                ProgressView()
                                    .progressViewStyle(CircularProgressViewStyle(tint: .white))
                            } else {
                                Image(systemName: "checkmark.circle.fill")
                                    .font(.system(size: 20))
                                Text("Set Username")
                                    .font(.system(size: 18, weight: .semibold))
                            }
                        }
                        .foregroundColor(.white)
                        .frame(maxWidth: .infinity)
                        .padding(.vertical, 18)
                        .background(
                            LinearGradient(
                                colors: (isLoading || errorMessage != nil || username.isEmpty) 
                                    ? [Color(red: 74/255, green: 74/255, blue: 74/255), Color(red: 58/255, green: 58/255, blue: 58/255)]
                                    : [Color(red: 127/255, green: 108/255, blue: 255/255), Color(red: 108/255, green: 99/255, blue: 255/255)],
                                startPoint: .topLeading,
                                endPoint: .bottomTrailing
                            )
                        )
                        .cornerRadius(24)
                        .shadow(
                            color: (isLoading || errorMessage != nil || username.isEmpty) 
                                ? Color.clear 
                                : Color(red: 127/255, green: 108/255, blue: 255/255).opacity(0.2),
                            radius: 16,
                            x: 0,
                            y: 6
                        )
                    }
                    .disabled(isLoading || errorMessage != nil || username.isEmpty)
                    .padding(.horizontal, 24)
                }
                
                Spacer()
            }
        }
    }
    
    private func handleSubmit() {
        guard isValidUsername(username) else {
            errorMessage = "Invalid username format."
            return
        }
        
        isLoading = true
        errorMessage = nil
        
        Task {
            do {
                // Use the set_username RPC function (same as React Native)
                let result: Bool = try await SupabaseManager.client
                    .rpc("set_username", params: ["new_username": AnyCodable(username.lowercased())])
                    .execute()
                    .value
                
                if result {
                    await MainActor.run {
                        isLoading = false
                        isPresented = false
                        onSuccess()
                    }
                } else {
                    await MainActor.run {
                        isLoading = false
                        errorMessage = "Failed to set username. Please try again."
                    }
                }
            } catch {
                await MainActor.run {
                    isLoading = false
                    // Check error message for common issues
                    let errorDesc = error.localizedDescription.lowercased()
                    if errorDesc.contains("unique") || errorDesc.contains("already") || errorDesc.contains("taken") {
                        errorMessage = "Username is already taken. Please choose another."
                    } else if errorDesc.contains("invalid") || errorDesc.contains("constraint") {
                        errorMessage = "Invalid username format. Please use 3-30 characters (letters, numbers, underscores only)."
                    } else {
                        errorMessage = "Failed to set username. Please try again."
                    }
                }
            }
        }
    }
}

#Preview {
    UsernameSetupView(isPresented: .constant(true), onSuccess: {})
}

