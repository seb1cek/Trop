//
//  TropWidgetsBundle.swift
//  TropWidgetsExtension
//

import SwiftUI
import WidgetKit

@main
struct TropWidgetsBundle: WidgetBundle {
    var body: some Widget {
        TropNowPlayingWidget()
        TropQuickActionsWidget()
        TropLiveActivityWidget()
    }
}
