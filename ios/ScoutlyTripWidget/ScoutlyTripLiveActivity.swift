import ActivityKit
import SwiftUI
import WidgetKit

// Lock Screen card and Dynamic Island for the traveller's next flight.
// The Flutter side (lib/core/live/trip_live_activity.dart) writes the values
// into the shared App Group; keys here must match its payload().

// The live_activities plugin looks for attributes with EXACTLY this name.
struct LiveActivitiesAppAttributes: ActivityAttributes, Identifiable {
  public typealias LiveDeliveryData = ContentState
  public struct ContentState: Codable, Hashable {}
  var id = UUID()
}

extension LiveActivitiesAppAttributes {
  func prefixedKey(_ key: String) -> String { "\(id)_\(key)" }
}

private let sharedDefault = UserDefaults(suiteName: "group.com.scoutly.app")!

private let teal = Color(red: 0x0E / 255, green: 0x5A / 255, blue: 0x67 / 255)
private let amber = Color(red: 0xE8 / 255, green: 0xA1 / 255, blue: 0x2F / 255)
private let sand = Color(red: 0xFB / 255, green: 0xF6 / 255, blue: 0xEA / 255)

/// The flight as Flutter sent it.
private struct Trip {
  let flightNumber: String
  let airline: String
  let originCode: String
  let originCity: String
  let destinationCode: String
  let destinationCity: String
  let departure: Date
  let arrival: Date
  let boarding: Date
  let seats: String
  let bookingRef: String
  let arabic: Bool

  init(_ attributes: LiveActivitiesAppAttributes) {
    func text(_ key: String) -> String {
      sharedDefault.string(forKey: attributes.prefixedKey(key)) ?? ""
    }
    func time(_ key: String) -> Date {
      Date(timeIntervalSince1970: TimeInterval(
        sharedDefault.integer(forKey: attributes.prefixedKey(key))))
    }
    flightNumber = text("flightNumber")
    airline = text("airline")
    originCode = text("originCode")
    originCity = text("originCity")
    destinationCode = text("destinationCode")
    destinationCity = text("destinationCity")
    departure = time("departureAt")
    arrival = time("arrivalAt")
    boarding = time("boardingAt")
    seats = text("seats")
    bookingRef = text("bookingRef")
    arabic = text("lang") == "ar"
  }

  func label(_ ar: String, _ en: String) -> String { arabic ? ar : en }
}

/// Where the flight is, judged from the clock when the view is drawn. The
/// app refreshes the activity when opened; iOS marks it stale on landing.
private enum Phase {
  case before, boarding, inAir, landed

  init(_ trip: Trip, stale: Bool, now: Date = Date()) {
    if stale || now >= trip.arrival { self = .landed }
    else if now >= trip.departure { self = .inAir }
    else if now >= trip.boarding { self = .boarding }
    else { self = .before }
  }
}

/// "Departs in 1:23:45" / "Lands in 0:42:10" / "Landed", counting by itself.
private struct StatusLine: View {
  let trip: Trip
  let phase: Phase

  var body: some View {
    switch phase {
    case .before, .boarding:
      HStack(spacing: 4) {
        Text(phase == .boarding
          ? trip.label("الصعود الآن · يقلع خلال", "Boarding · departs in")
          : trip.label("يقلع خلال", "Departs in"))
        Text(timerInterval: Date()...max(Date(), trip.departure), countsDown: true)
          .monospacedDigit()
      }
    case .inAir:
      HStack(spacing: 4) {
        Text(trip.label("في الجو · يصل خلال", "In the air · lands in"))
        Text(timerInterval: Date()...max(Date(), trip.arrival), countsDown: true)
          .monospacedDigit()
      }
    case .landed:
      Text(trip.label("وصلت. حمداً على السلامة", "Landed. Welcome!"))
    }
  }
}

private struct Endpoint: View {
  let code: String
  let city: String
  let time: Date
  var alignment: HorizontalAlignment = .leading

  var body: some View {
    VStack(alignment: alignment, spacing: 2) {
      Text(code).font(.system(size: 24, weight: .bold)).foregroundStyle(teal)
      Text(city).font(.caption).foregroundStyle(.secondary).lineLimit(1)
      Text(time, style: .time).font(.caption2.weight(.semibold))
    }
  }
}

/// A dashed line with a plane at how far the flight has got.
private struct Route: View {
  let trip: Trip
  let phase: Phase

  var body: some View {
    let progress: Double = {
      switch phase {
      case .before, .boarding: return 0
      case .landed: return 1
      case .inAir:
        let total = trip.arrival.timeIntervalSince(trip.departure)
        guard total > 0 else { return 0.5 }
        return min(1, max(0, Date().timeIntervalSince(trip.departure) / total))
      }
    }()
    GeometryReader { geo in
      ZStack(alignment: .leading) {
        Path { p in
          p.move(to: CGPoint(x: 0, y: geo.size.height / 2))
          p.addLine(to: CGPoint(x: geo.size.width, y: geo.size.height / 2))
        }
        .stroke(teal.opacity(0.35), style: StrokeStyle(lineWidth: 1.5, dash: [4, 4]))
        Image(systemName: "airplane")
          .foregroundStyle(amber)
          .offset(x: max(0, geo.size.width * progress - 10))
      }
    }
    .frame(height: 20)
  }
}

struct ScoutlyTripLiveActivity: Widget {
  var body: some WidgetConfiguration {
    ActivityConfiguration(for: LiveActivitiesAppAttributes.self) { context in
      // Lock Screen / banner.
      let trip = Trip(context.attributes)
      let phase = Phase(trip, stale: context.isStale)
      VStack(alignment: .leading, spacing: 10) {
        HStack {
          Text("Scoutly").font(.caption.weight(.bold)).foregroundStyle(teal)
          Spacer()
          Text("\(trip.airline) \(trip.flightNumber)")
            .font(.caption.weight(.semibold))
        }
        HStack(alignment: .center, spacing: 10) {
          Endpoint(code: trip.originCode, city: trip.originCity, time: trip.departure)
          Route(trip: trip, phase: phase)
          Endpoint(code: trip.destinationCode, city: trip.destinationCity,
                   time: trip.arrival, alignment: .trailing)
        }
        HStack {
          StatusLine(trip: trip, phase: phase)
            .font(.subheadline.weight(.semibold))
          Spacer()
          if !trip.seats.isEmpty {
            Text("\(trip.label("المقعد", "Seat")) \(trip.seats)")
              .font(.caption).foregroundStyle(.secondary)
          }
        }
      }
      .padding(16)
      .activityBackgroundTint(sand)
      .activitySystemActionForegroundColor(teal)
      .environment(\.layoutDirection, trip.arabic ? .rightToLeft : .leftToRight)

    } dynamicIsland: { context in
      let trip = Trip(context.attributes)
      let phase = Phase(trip, stale: context.isStale)
      return DynamicIsland {
        DynamicIslandExpandedRegion(.leading) {
          Endpoint(code: trip.originCode, city: trip.originCity, time: trip.departure)
            .padding(.leading, 4)
        }
        DynamicIslandExpandedRegion(.trailing) {
          Endpoint(code: trip.destinationCode, city: trip.destinationCity,
                   time: trip.arrival, alignment: .trailing)
            .padding(.trailing, 4)
        }
        DynamicIslandExpandedRegion(.center) {
          Text("\(trip.airline) \(trip.flightNumber)")
            .font(.caption.weight(.semibold))
        }
        DynamicIslandExpandedRegion(.bottom) {
          VStack(spacing: 6) {
            Route(trip: trip, phase: phase)
            HStack {
              StatusLine(trip: trip, phase: phase).font(.caption.weight(.semibold))
              Spacer()
              if !trip.seats.isEmpty {
                Text(trip.seats).font(.caption2).foregroundStyle(.secondary)
              }
            }
          }
        }
      } compactLeading: {
        HStack(spacing: 3) {
          Image(systemName: "airplane").foregroundStyle(amber)
          Text(trip.originCode).font(.caption2.weight(.bold))
        }
      } compactTrailing: {
        switch phase {
        case .landed:
          Image(systemName: "checkmark.circle.fill").foregroundStyle(amber)
        case .inAir:
          Text(timerInterval: Date()...max(Date(), trip.arrival), countsDown: true)
            .monospacedDigit().font(.caption2).frame(maxWidth: 52)
        default:
          Text(timerInterval: Date()...max(Date(), trip.departure), countsDown: true)
            .monospacedDigit().font(.caption2).frame(maxWidth: 52)
        }
      } minimal: {
        Image(systemName: "airplane").foregroundStyle(amber)
      }
      .keylineTint(teal)
    }
  }
}
