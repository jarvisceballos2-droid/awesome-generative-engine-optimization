// PhotoCreditsView.swift
// Kitchen Brain: Settings → About → "Photo credits": every photo from Wikimedia Commons with its photographer and
// licence, each linked to the photo's own page. The recipe page shows the same line for its own picture.

import SwiftUI

struct PhotoCreditsView: View {
    @Environment(\.dismiss) private var dismiss
    private let photos = WebPhotos.all

    var body: some View {
        ScrollView {
            LazyVStack(alignment: .leading, spacing: 0) {
                Button(SettingsText.back) { dismiss() }
                    .buttonStyle(.pilotQuiet())
                    .padding(.leading, -PilotSpace.m)
                Text(SettingsText.photoCredits)
                    .pilotText(.title)
                    .foregroundStyle(PilotColor.ink)
                    .accessibilityAddTraits(.isHeader)
                Text(SettingsText.photoCreditsLead)
                    .pilotText(.body)
                    .foregroundStyle(PilotColor.ink2)
                    .fixedSize(horizontal: false, vertical: true)
                    .padding(.top, PilotSpace.s)
                    .padding(.bottom, PilotSpace.l)
                ForEach(photos, id: \.id) { entry in
                    row(entry.photo)
                }
            }
            .padding(.horizontal, PilotLayout.margin)
            .padding(.vertical, PilotSpace.l)
        }
        .background(PilotColor.canvas.ignoresSafeArea())
        .toolbar(.hidden, for: .navigationBar)
    }

    @ViewBuilder private func row(_ photo: WebPhoto) -> some View {
        let words = VStack(alignment: .leading, spacing: 2) {
            Text(WebPhotos.fileTitle(photo)).pilotText(.label).foregroundStyle(PilotColor.ink).lineLimit(2)
            Text(photo.credit).pilotText(.meta).foregroundStyle(PilotColor.ink2)
        }
        .multilineTextAlignment(.leading)
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(.vertical, PilotSpace.s)
        if let page = photo.page {
            Link(destination: page) { words }
        } else {
            words
        }
    }
}
