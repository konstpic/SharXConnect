import SwiftUI
import WidgetKit

@main
struct SharXConnectWidgetBundle: WidgetBundle {
    var body: some Widget {
        SharXVPNLiveActivity()
        if #available(iOS 18.0, *) {
            VPNControlWidget()
            SharXVPNHomeWidget()
        }
    }
}
