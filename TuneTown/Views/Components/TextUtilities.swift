import SwiftUI
import Foundation

struct TextUtilities {
    // Estimate text width based on font and character count
    static func estimateTextWidth(text: String, fontSize: CGFloat, fontFamily: String = "system") -> CGFloat {
        var charWidthMultiplier: CGFloat = 0.68 // Default multiplier
        
        if fontFamily.contains("MonumentExtended") || fontFamily.contains("monument") {
            charWidthMultiplier = 0.82 // Monument Extended is wider
        } else if fontFamily.contains("Satoshi") {
            charWidthMultiplier = 0.72 // Satoshi Regular
        }
        
        // Account for spaces being narrower than average characters
        let spaceCount = text.filter { $0 == " " }.count
        let letterCount = text.count - spaceCount
        let spaceWidth = fontSize * 0.38 // Space width estimate
        let letterWidth = fontSize * charWidthMultiplier
        
        // Balanced buffer for accuracy
        let estimatedWidth = (CGFloat(letterCount) * letterWidth) + (CGFloat(spaceCount) * spaceWidth)
        return estimatedWidth * 1.12 // Buffer for accuracy
    }
    
    // Check if title should scroll
    static func shouldTitleScroll(_ title: String) -> Bool {
        let words = title.trimmingCharacters(in: .whitespaces).split(separator: " ")
        let hasLongWord = words.contains { $0.count >= 8 }
        let hasMultipleWords = words.count >= 2
        let isLongTitle = title.count >= 20
        
        return (hasLongWord && hasMultipleWords) || isLongTitle
    }
    
    // Extract first artist name from artist string
    static func getFirstArtistName(_ artistString: String) -> String {
        guard !artistString.isEmpty else { return "Unknown Artist" }
        
        // Split by common delimiters used in music metadata
        let delimiters = [",", "&", " and ", " feat.", " featuring ", " ft.", " x ", " X "]
        
        var firstArtist = artistString
        for delimiter in delimiters {
            if let index = firstArtist.range(of: delimiter) {
                firstArtist = String(firstArtist[..<index.lowerBound]).trimmingCharacters(in: .whitespaces)
                break
            }
        }
        
        return firstArtist.isEmpty ? "Unknown Artist" : firstArtist
    }
    
    // Calculate font size for card based on width
    static func calculateFontSize(for cardWidth: CGFloat, baseDivisor: CGFloat = 20) -> CGFloat {
        return max(8, cardWidth / baseDivisor)
    }
}

// Processed text result with sizing information
struct ProcessedText {
    let lines: [String]
    let fontSize: CGFloat
    let lineHeight: CGFloat
    let totalHeight: CGFloat
}

// Text processor for dynamic sizing and wrapping
class TextProcessor {
    static func processText(
        text: String,
        initialFontSize: CGFloat,
        minFontSize: CGFloat,
        maxWidth: CGFloat,
        maxLines: Int,
        preventEllipsis: Bool = false
    ) -> ProcessedText {
        var currentFontSize = initialFontSize
        var processedLines: [String] = []
        let absoluteMinFontSize = max(6, minFontSize * 0.5)
        
        while currentFontSize >= absoluteMinFontSize {
            let words = text.split(separator: " ").map(String.init)
            var tempLines: [String] = []
            var currentLine = ""
            
            for word in words {
                let testLine = currentLine.isEmpty ? word : "\(currentLine) \(word)"
                let testWidth = TextUtilities.estimateTextWidth(text: testLine, fontSize: currentFontSize)
                
                if testWidth <= maxWidth || currentLine.isEmpty {
                    currentLine = testLine
                } else {
                    if tempLines.count < maxLines - 1 {
                        tempLines.append(currentLine)
                        currentLine = word
                        
                        // Check if single word is too long
                        let wordWidth = TextUtilities.estimateTextWidth(text: word, fontSize: currentFontSize)
                        if wordWidth > maxWidth {
                            break // Need smaller font
                        }
                    } else {
                        // On the last allowed line, accumulate the rest
                        currentLine = "\(currentLine) \(word)"
                    }
                }
            }
            
            if !currentLine.isEmpty {
                tempLines.append(currentLine)
            }
            
            // Check if we have too many lines or any line exceeds maxWidth
            let needsShrinking = tempLines.count > maxLines || tempLines.contains { line in
                TextUtilities.estimateTextWidth(text: line, fontSize: currentFontSize) > maxWidth
            }
            
            if !needsShrinking {
                processedLines = Array(tempLines.prefix(maxLines))
                
                // Apply ellipsis to last line if needed and allowed
                if !preventEllipsis && !processedLines.isEmpty,
                   let lastLine = processedLines.last,
                   TextUtilities.estimateTextWidth(text: lastLine, fontSize: currentFontSize) > maxWidth {
                    var ellipsisLine = lastLine
                    while !ellipsisLine.isEmpty &&
                          TextUtilities.estimateTextWidth(text: "\(ellipsisLine)…", fontSize: currentFontSize) > maxWidth {
                        ellipsisLine = String(ellipsisLine.dropLast())
                    }
                    processedLines[processedLines.count - 1] = ellipsisLine + "…"
                }
                
                let lineHeight = currentFontSize * 1.2
                return ProcessedText(
                    lines: processedLines,
                    fontSize: currentFontSize,
                    lineHeight: lineHeight,
                    totalHeight: CGFloat(processedLines.count) * lineHeight
                )
            }
            
            // Already at the smallest size and it still doesn't fit: stop and use the fallback.
            // Without this the size stays clamped at the minimum and the loop never ends, which
            // froze the app on small cards with a long one-word artist name ("PinkPantheress"
            // on a 100 pt card in the crate-dig grid).
            if currentFontSize <= absoluteMinFontSize { break }

            // Reduce font size more aggressively
            currentFontSize = max(absoluteMinFontSize, currentFontSize - 2)
        }
        
        // Fallback: Use minimum size
        let words = text.split(separator: " ").map(String.init)
        let lines = Array(words.chunked(into: maxLines).map { $0.joined(separator: " ") })
        var finalLines = Array(lines.prefix(maxLines))
        // Lines still too wide at the smallest size are cut with "…" (unless that's not allowed).
        if !preventEllipsis {
            finalLines = finalLines.map { line in
                guard TextUtilities.estimateTextWidth(text: line, fontSize: absoluteMinFontSize) > maxWidth else { return line }
                var cut = line
                while !cut.isEmpty && TextUtilities.estimateTextWidth(text: "\(cut)…", fontSize: absoluteMinFontSize) > maxWidth {
                    cut = String(cut.dropLast())
                }
                return cut + "…"
            }
        }
        let lineHeight = absoluteMinFontSize * 1.2
        
        return ProcessedText(
            lines: finalLines,
            fontSize: absoluteMinFontSize,
            lineHeight: lineHeight,
            totalHeight: CGFloat(finalLines.count) * lineHeight
        )
    }
}

// Helper extension for chunking arrays
extension Array {
    func chunked(into size: Int) -> [[Element]] {
        return stride(from: 0, to: count, by: size).map {
            Array(self[$0..<Swift.min($0 + size, count)])
        }
    }
}

