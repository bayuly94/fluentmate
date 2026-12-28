import FluentMateCore
import SwiftUI

struct CorrectionCardView: View {
    let correction: MessageCorrection

    var body: some View {
        if correction.hasCorrection {
            VStack(alignment: .leading, spacing: 6) {
                HStack(spacing: 6) {
                    Image(systemName: "sparkles")
                        .font(.system(size: 10, weight: .semibold))
                        .foregroundStyle(.orange)
                    Text("Koreksi")
                        .font(.caption2)
                        .fontWeight(.semibold)
                        .foregroundStyle(.secondary)
                    if let topic = correction.grammarTopic, !topic.isEmpty {
                        Text(topic)
                            .font(.caption2)
                            .fontWeight(.medium)
                            .foregroundStyle(.orange.opacity(0.9))
                            .padding(.horizontal, 7)
                            .padding(.vertical, 2)
                            .background(Color.orange.opacity(0.10), in: Capsule())
                    }
                }

                if let corrected = correction.correctedText, !corrected.isEmpty {
                    Text(corrected)
                        .font(.callout)
                        .fontWeight(.medium)
                        .textSelection(.enabled)
                }

                if let alt = correction.naturalAlternative,
                   !alt.isEmpty,
                   alt.lowercased() != correction.correctedText?.lowercased() {
                    Text("Lebih natural: \(alt)")
                        .font(.caption)
                        .italic()
                        .foregroundStyle(.secondary)
                        .textSelection(.enabled)
                }

                if let explanation = correction.explanationID, !explanation.isEmpty {
                    Text(explanation)
                        .font(.caption)
                        .foregroundStyle(.secondary)
                        .lineSpacing(2)
                        .fixedSize(horizontal: false, vertical: true)
                        .textSelection(.enabled)
                }
            }
            .padding(.horizontal, 14)
            .padding(.vertical, 11)
            .background(
                Color.orange.opacity(0.04),
                in: RoundedRectangle(cornerRadius: 12, style: .continuous)
            )
            .overlay(
                RoundedRectangle(cornerRadius: 12, style: .continuous)
                    .strokeBorder(Color.orange.opacity(0.16), lineWidth: 0.75)
            )
        } else {
            HStack(spacing: 4) {
                Image(systemName: "checkmark")
                    .font(.caption2)
                    .foregroundStyle(.secondary)
                Text("Sudah natural")
                    .font(.caption2)
                    .foregroundStyle(.secondary)
            }
            .padding(.trailing, 4)
        }
    }
}
