import DesignSystem
import Models
import SwiftUI

/// The bedroom: wall, floor, furniture and the plates (`screens/home.html`, and on iPad
/// `ipad-home-portrait.html` and `home-wide.css`).
///
/// Everything is placed from the layout's `RoomPlan`, so the art and the tap areas stay
/// together at every size and in every arrangement. The drawings are decorative; each control is one button with
/// its own label and hint (RD-01.2).
struct RoomCanvas: View {
    static let largestTextSize = DynamicTypeSize.xxxLarge

    let layout: RoomLayout
    let content: HomeRoomContent
    let open: (RoomControl) -> Void
    /// Opens a saved look from its frame under the shelf (Phase 12a).
    var openLook: (Look.ID) -> Void = { _ in }

    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Environment(\.roomIsStillImage) private var isStillImage
    @Environment(\.colorScheme) private var colorScheme
    @Environment(\.setDarkMode) private var setDarkMode
    @Environment(\.openRoomWindow) private var openWindow

    /// Maya wakes when the lights come back on (N3): her z's fade and she wags, then she
    /// settles back to sleep. Counts each wake, so each one starts its own wag.
    @State private var mayaWakes = 0
    @State private var mayaIsAwake = false

    /// Where everything sits: the phone's room, or the iPad's tall or wide room (Phase 15a).
    private var plan: RoomPlan { layout.plan }

    var body: some View {
        ZStack(alignment: .topLeading) {
            backdrop
            wall
            floor
            bed
            title
            tourSpots
        }
        .frame(width: layout.size.width, height: layout.contentHeight, alignment: .topLeading)
        .clipped()
        // The plates are drawn at a fixed size on the art, so their words stop growing at the
        // largest standard size. The room never shows past it: at the accessibility sizes Home
        // shows the banner and large rows instead (`HomeLayout`, `home-ax.html`, RD-01.5).
        .dynamicTypeSize(...Self.largestTextSize)
        .accessibilityElement(children: .contain)
        // Which arrangement shows, for the UI tests: home.room.upright, .tall or .wide.
        .accessibilityIdentifier("home.room.\(plan.kind.rawValue)")
        .onChange(of: colorScheme) { old, new in
            if old == .dark, new == .light, !isStillImage {
                mayaWakes += 1
                mayaIsAwake = true
            }
        }
        .task(id: mayaWakes) {
            guard mayaWakes > 0 else { return }
            try? await Task.sleep(for: .seconds(2.5))
            mayaIsAwake = false
        }
    }

    // MARK: - Wall and floor

    private var backdrop: some View {
        ZStack(alignment: .topLeading) {
            Color.nook.wallGradient
            Color.nook.floorGradient
                .frame(height: max(0, layout.contentHeight - layout.floorY))
                .offset(y: layout.floorY)
            Color.nook.floorLine
                .frame(height: 2)
                .offset(y: layout.floorY)
        }
        .frame(width: layout.size.width, height: layout.contentHeight, alignment: .topLeading)
        .accessibilityHidden(true)
    }

    private var wall: some View {
        ZStack(alignment: .topLeading) {
            window
            art(.shelfTop, at: plan.shelfTop)
            shelfFrames
            art(.calendar, at: plan.calendar)
            wardrobe
            nameSign
        }
    }

    private var floor: some View {
        ZStack(alignment: .topLeading) {
            art(.rug, at: plan.rug)
            LampGlow(isNight: content.window.lightsTheLamp)
                .roomFrame(layout.rect(plan.lampGlow))
            art(.desk, at: plan.desk)
            art(.laptop, at: plan.laptop)
            lamp
            art(.chair, at: plan.chair)
            maya
            suitcase
            hamper
            savedLooksPlate
            occasion
            laptopScreen
            drawers
        }
    }

    // MARK: - Pieces

    /// The window follows the weather (RD-01.4), and VoiceOver reads the weather it shows, so the
    /// room tells everyone the same thing. While it shows weather, a tap opens today's weather
    /// with Apple Weather's credit (D32, N10).
    private var window: some View {
        let window = content.window
        return ZStack {
            RoomArtImage(window.art)
                .id(window)
                .transition(.opacity)
        }
        .animation(.easeInOut(duration: 0.4), value: window)
        .roomWindowButton(window, open: openWindow)
        .roomFrame(layout.rect(plan.window))
        .accessibilitySortPriority(Double(RoomControl.allCases.count) + 0.5)
    }

    /// Maya asleep on the rug with her z's (RD-12). Decoration only: hidden from VoiceOver, and
    /// taps go through her to nothing. When the lights come back on she wakes for a moment
    /// (N3): her z's fade out, and she wags unless Reduce Motion is on.
    private var maya: some View {
        ZStack(alignment: .topLeading) {
            MayaWag(wakes: mayaWakes, wags: !reduceMotion)
                .roomFrame(layout.rect(plan.maya))
            SleepyZs(scale: layout.scale * plan.mayaScale, animates: !reduceMotion && !isStillImage)
                .roomFrame(layout.rect(plan.mayaZs))
                .opacity(mayaIsAwake ? 0 : 1)
                .animation(.easeInOut(duration: 0.4), value: mayaIsAwake)
        }
        .allowsHitTesting(false)
        .accessibilityHidden(true)
    }

    /// The desk lamp is the light switch (N3, decided 6 November 2026): a tap turns the lights
    /// off for dark mode, or back on for light mode, for the whole app. The same choice as the
    /// Dark mode switch in Profile.
    private var lamp: some View {
        let lightsOn = colorScheme == .light
        return ZStack(alignment: .topLeading) {
            art(.lamp, at: plan.lamp)
                .allowsHitTesting(false)
                .accessibilityHidden(true)
            Button {
                setDarkMode(lightsOn)
            } label: {
                Color.clear.contentShape(Rectangle())
            }
            .buttonStyle(RoomControlButtonStyle())
            .hoverEffect(.highlight)
            .roomFrame(layout.lampTarget)
            .accessibilityLabel(Text("Lamp", bundle: .module, comment: "VoiceOver label for the desk lamp"))
            .accessibilityValue(
                lightsOn
                    ? Text("Lights on", bundle: .module, comment: "VoiceOver value of the lamp in light mode")
                    : Text("Lights off", bundle: .module, comment: "VoiceOver value of the lamp in dark mode")
            )
            .accessibilityHint(
                lightsOn
                    ? Text(
                        "Turns the lights off, for dark mode.", bundle: .module,
                        comment: "VoiceOver hint on the lamp in light mode")
                    : Text(
                        "Turns the lights on, for light mode.", bundle: .module,
                        comment: "VoiceOver hint on the lamp in dark mode")
            )
            .accessibilityIdentifier("home.lamp")
            // Right after the laptop on the desk, before the drawers.
            .accessibilitySortPriority(RoomControl.laptop.sortPriority - 0.5)
        }
    }

    private var wardrobe: some View {
        control(.wardrobe) {
            ZStack(alignment: .topLeading) {
                art(.wardrobe, at: plan.wardrobe)
                if !content.wardrobeIsEmpty {
                    art(.wardrobeRail, at: plan.wardrobeRail)
                    art(.flats, at: plan.wardrobeFlats)
                }
                ClosetPlate().roomFrame(layout.rect(plan.closetPlate))
            }
        }
    }

    private var nameSign: some View {
        control(.nameSign) {
            ZStack(alignment: .topLeading) {
                art(.nameSign, at: plan.sign)
                NameSignText(stored: content.signName)
                    .roomFrame(layout.rect(plan.signName))
            }
        }
    }

    /// The three frames under the shelf, holding her most recently saved looks (Phase 12a). Each
    /// look's frame is a button that opens it. A tap on an empty frame does what the shelf plate
    /// does, and VoiceOver skips it, since the plate is already there.
    private var shelfFrames: some View {
        ZStack(alignment: .topLeading) {
            art(.shelfFrames, at: plan.shelfFrames)
            // Over the same strip as the frames' 44-point tap areas, so an empty frame is as easy
            // to hit as a full one.
            Color.clear
                .contentShape(Rectangle())
                .onTapGesture { open(.savedLooks) }
                .roomFrame(layout.frameTargets.reduce(CGRect.null) { $0.union($1) })
                .accessibilityHidden(true)
            ForEach(Array(content.framedLooks.prefix(FramedLook.frameCount).enumerated()), id: \.element.id) {
                index, look in
                framedLook(look, at: index)
            }
        }
    }

    private func framedLook(_ look: FramedLook, at index: Int) -> some View {
        ZStack(alignment: .topLeading) {
            FramedLookArt(look: look, scale: layout.scale * plan.shelfScale)
                .roomFrame(layout.rect(plan.frameWindows[index]))
                .allowsHitTesting(false)
                .accessibilityHidden(true)
            Button {
                openLook(look.id)
            } label: {
                Color.clear.contentShape(Rectangle())
            }
            .buttonStyle(RoomControlButtonStyle())
            // A pointer on iPad shows what it's over (PRD §7.2).
            .hoverEffect(.highlight)
            .roomFrame(layout.frameTargets[index])
            .accessibilityLabel(
                Text(
                    "Saved look: \(look.name)", bundle: .module,
                    comment: "VoiceOver label for a frame under the shelf, with the look's name")
            )
            .accessibilityHint(Text("Opens this look.", bundle: .module, comment: "Hint on a saved look"))
            .accessibilityIdentifier("home.frame.\(index)")
            // Right after the shelf, in frame order.
            .accessibilitySortPriority(RoomControl.savedLooks.sortPriority - 0.1 * Double(index + 1))
        }
    }

    private var savedLooksPlate: some View {
        control(.savedLooks) {
            SavedLooksPlate().roomFrame(layout.rect(plan.savedPlate))
        }
    }

    private var occasion: some View {
        control(.occasion) {
            OccasionLabel(occasion: content.occasion).roomFrame(layout.rect(plan.occasion))
        }
    }

    private var laptopScreen: some View {
        control(.laptop) {
            LaptopLabel().roomFrame(layout.rect(plan.laptopScreen))
        }
    }

    private var drawers: some View {
        let titles = [
            String(localized: "Help", bundle: .module, comment: "Plate on the top desk drawer"),
            String(
                localized: "Feedback", bundle: .module, comment: "Plate on the middle desk drawer; opens Send feedback"),
            String(
                localized: "Privacy", bundle: .module,
                comment: "Plate on the bottom desk drawer; opens Privacy and terms"),
        ]
        let controls: [RoomControl] = [.helpDrawer, .feedbackDrawer, .privacyDrawer]
        return ZStack(alignment: .topLeading) {
            ForEach(Array(zip(controls, titles)), id: \.0) { control, title in
                let drawer = plan.rect(for: control)
                let plate = CGRect(
                    x: drawer.minX + plan.drawerPlateInset.minX,
                    y: drawer.minY + plan.drawerPlateInset.minY,
                    width: plan.drawerPlateInset.width,
                    height: plan.drawerPlateInset.height
                )
                self.control(control) {
                    DrawerPlate(title: title).roomFrame(layout.rect(plate))
                }
            }
        }
    }

    private var suitcase: some View {
        control(.suitcase) {
            ZStack(alignment: .topLeading) {
                // The room's own suitcase for the main closet; the chosen suitcase's drawing for a
                // suitcase (Phase 13). Every drawing keeps its face where the plates sit.
                art(content.source.icon?.art ?? .suitcase, at: plan.suitcaseArt)
                SourceNamePlate(source: content.source).roomFrame(layout.rect(plan.sourcePlate))
                ScopePlate(source: content.source).roomFrame(layout.rect(plan.scopePlate))
            }
        }
    }

    /// Faded and empty when tracking is off, empty when all is clean, and a heap of clothes
    /// when there's washing, taller when there's a lot (RD-11, `HamperLook`).
    private var hamper: some View {
        let look = HamperLook(hamper: content.hamper)
        return control(.hamper) {
            ZStack(alignment: .topLeading) {
                art(look.art, at: plan.hamperArt(for: look))
                LaundryPlate(hamper: content.hamper).roomFrame(layout.rect(plan.laundryPlate))
            }
        }
    }

    /// Where Home's quick tour shines its spotlight: the drawn laptop, wardrobe, suitcase and
    /// sign, which are bigger than their tap areas (Phase 16a). Invisible, and taps and VoiceOver
    /// go to the controls themselves.
    private var tourSpots: some View {
        let spots: [(RoomControl, CGRect)] = [
            (.laptop, plan.laptop), (.wardrobe, plan.wardrobe), (.suitcase, plan.suitcase), (.nameSign, plan.sign),
        ]
        return ZStack(alignment: .topLeading) {
            ForEach(spots, id: \.0) { control, stage in
                let spot = layout.rect(stage)
                // Anchored before it's positioned: `.position` fills the canvas, and the spot
                // must measure only itself.
                Color.clear
                    .frame(width: spot.width, height: spot.height)
                    .homeTourAnchor(control, content: content, open: open, focus: false)
                    .position(x: spot.midX, y: spot.midY)
            }
        }
        .allowsHitTesting(false)
        .accessibilityHidden(true)
    }

    private var bed: some View {
        RoomArtImage(.bed)
            .roomFrame(layout.bed)
            .accessibilityHidden(true)
    }

    private var title: some View {
        Text("Nifty Outfit Nook", bundle: .module, comment: "The app's name, as the Home title")
            .nookTextStyle(.display)
            .foregroundStyle(.nook.textPrimary)
            .lineLimit(1)
            .minimumScaleFactor(0.5)
            .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .leading)
            .roomFrame(layout.rect(plan.title))
            .accessibilityAddTraits(.isHeader)
            .accessibilitySortPriority(Double(RoomControl.allCases.count + 1))
    }

    // MARK: - Helpers

    private func art(_ art: RoomArt, at stage: CGRect) -> some View {
        RoomArtImage(art).roomFrame(layout.rect(stage))
    }

    /// A control: what's drawn for it, with a button over its tap area.
    private func control<Drawing: View>(_ control: RoomControl, @ViewBuilder drawing: () -> Drawing) -> some View {
        ZStack(alignment: .topLeading) {
            drawing()
                .allowsHitTesting(false)
                .accessibilityHidden(true)
            Button {
                open(control)
            } label: {
                Color.clear.contentShape(Rectangle())
            }
            .buttonStyle(RoomControlButtonStyle())
            // A pointer on iPad shows what it's over (PRD §7.2).
            .hoverEffect(.highlight)
            .roomFrame(layout.target(plan.rect(for: control)))
            .accessibilityLabel(control.accessibilityLabel(for: content))
            .accessibilityHint(control.accessibilityHint(for: content))
            .accessibilityIdentifier(control.identifier)
            .accessibilitySortPriority(control.sortPriority)
            .homeTourFocus(control)
        }
    }
}

extension View {
    /// Home's window in any layout (N10): a button that opens the weather sheet when `open` is
    /// set, otherwise a drawing that VoiceOver reads as an image. The plain window says nothing.
    func roomWindowButton(_ window: RoomWindow, open: OpenRoomWindowAction?) -> some View {
        modifier(RoomWindowButton(window: window, open: open))
    }
}

private struct RoomWindowButton: ViewModifier {
    let window: RoomWindow
    let open: OpenRoomWindowAction?

    func body(content: Content) -> some View {
        if let open {
            Button {
                open()
            } label: {
                content.contentShape(Rectangle())
            }
            .buttonStyle(RoomControlButtonStyle())
            .hoverEffect(.highlight)
            .accessibilityElement(children: .ignore)
            .accessibilityLabel(window.accessibilityLabel ?? "")
            .accessibilityHint(WeatherAboutText.windowHint)
            .accessibilityAddTraits(.isButton)
            .accessibilityIdentifier("home.window")
        } else {
            content
                .allowsHitTesting(false)
                .accessibilityElement(children: .ignore)
                .accessibilityLabel(window.accessibilityLabel ?? "")
                .accessibilityAddTraits(.isImage)
                .accessibilityIdentifier("home.window")
                .accessibilityHidden(window.accessibilityLabel == nil)
        }
    }
}

extension EnvironmentValues {
    /// True when the room is drawn to a still image (the snapshot tests), so nothing in it
    /// moves. Never set in the app.
    @Entry var roomIsStillImage = false
}

/// No visible change on the invisible tap area itself; the press shows as a soft dim over the
/// object instead, so she sees which piece she touched.
private struct RoomControlButtonStyle: ButtonStyle {
    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .background {
                if configuration.isPressed {
                    NookRadius.shape(NookRadius.plateSlim)
                        .fill(Color.nook.textPrimary.opacity(0.08))
                }
            }
    }
}
