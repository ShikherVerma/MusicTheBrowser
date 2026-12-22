// Copyright 2026 The Music Browser Authors. MPL-2.0.

import XCTest

@testable import Brave

/// Fair Music Browser: the address field's "On Your Device" lists a page once (fair-qa round 3:
/// "adele hello - Google Search" twice, history kept the results page with and without Google's
/// viewer state in the fragment).
final class SiteOnePerPageTests: XCTestCase {
  private func site(_ url: String, _ title: String = "adele hello - Google Search") -> Site {
    Site(url: url, title: title, siteType: .history)
  }

  func testAddressesDifferingInTheirFragmentAreOnePage() {
    let page = "https://www.google.com/search?q=adele%20hello&ie=utf-8&oe=utf-8"
    let sites = Site.onePerPage([
      site(page + "#sv=CAUSGQoIMzllYjc0OTESC1lRSHNYTWdsQzlBGAAgv6nd1QVSAggB"),
      site(page),
      site(page + "#sv=CAUSGQoIMzllYjc0OTESC1lRSHNYTWdsQzlBGAAYACCthaegAzoAUgIIAQ"),
    ])
    XCTAssertEqual(sites.map(\.url), [page])
  }

  func testOtherPagesStay() {
    let sites = Site.onePerPage([
      site("https://www.google.com/search?q=adele+hello#sv=a"),
      site("https://www.google.com/search?q=adele+hello#sv=b"),
      site("https://www.google.com/search?q=adele+someone+like+you", "adele someone like you"),
      site("https://m.youtube.com/watch?v=YQHsXMglC9A", "Adele - Hello - YouTube"),
    ])
    XCTAssertEqual(
      sites.map(\.url),
      [
        "https://www.google.com/search?q=adele+hello#sv=a",
        "https://www.google.com/search?q=adele+someone+like+you",
        "https://m.youtube.com/watch?v=YQHsXMglC9A",
      ]
    )
  }
}
