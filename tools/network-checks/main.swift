// Which strategy a network gets, when the tunnel restarts, and Wi-Fi names. Run with tools/check-network.sh.
func check(_ ok: Bool, _ what: String) { precondition(ok, what) }

// The network below the tunnel.
check(NetworkKind(isConnected: true, interfaces: [.other, .cellular]) == .mobile, "skips the tunnel")
check(NetworkKind(isConnected: true, interfaces: [.wifi, .cellular]) == .wifi, "the preferred one counts")
check(NetworkKind(isConnected: true, interfaces: [.cellular, .wifi]) == .mobile, "Wi-Fi Assist")
check(NetworkKind(isConnected: true, interfaces: [.wired]) == .wifi, "a cable counts as Wi-Fi")
check(NetworkKind(isConnected: true, interfaces: [.other]) == nil, "only the tunnel")
check(NetworkKind(isConnected: false, interfaces: [.cellular]) == nil, "no internet")

// The strategy.
check(NetworkKind.mobile.usesMobileStrategy(["b"], insteadOf: ["a"]), "mobile")
check(!NetworkKind.wifi.usesMobileStrategy(["b"], insteadOf: ["a"]), "Wi-Fi")
check(!NetworkKind.mobile.usesMobileStrategy(["a"], insteadOf: ["a"]), "equal")
check(!NetworkKind.mobile.usesMobileStrategy(nil, insteadOf: ["a"]), "same as Wi-Fi")

// A lasting change ends the tunnel once.
var watch = NetworkWatch(startedOn: .wifi)
check(watch.saw(.wifi) == .nothing && watch.saw(nil) == .nothing, "same network")
check(watch.saw(.mobile) == .startTimer && watch.saw(.mobile) == .nothing, "one timer")
check(watch.settled(iOSRestarts: true) == .endTunnel, "ends")
check(watch.settled(iOSRestarts: true) == .nothing && watch.saw(.mobile) == .nothing, "only once")

// A handoff that comes back, or loses the internet, does nothing.
watch = NetworkWatch(startedOn: .mobile)
check(watch.saw(.wifi) == .startTimer && watch.saw(.mobile) == .stopTimer, "came back")
check(watch.settled(iOSRestarts: true) == .nothing, "a late timer")
check(watch.saw(.wifi) == .startTimer && watch.saw(nil) == .stopTimer && watch.saw(.wifi) == .startTimer, "waits anew")

// Without "Keep the bypass on" the app is told, and told again when it fits.
check(watch.settled(iOSRestarts: false) == .tellApp && watch.saw(nil) == .nothing, "tells the app")
check(watch.saw(.mobile) == .fitsAgain && watch.saw(.wifi) == .startTimer, "fits again")

// Wi-Fi names.
check(WiFiNames.adding("  Home 5G \n", to: []) == ["Home 5G"], "trims")
check(WiFiNames.adding("home", to: ["Home"]) == ["Home", "home"], "case matters")
check(WiFiNames.adding("Home", to: ["Home"]) == nil && WiFiNames.adding(" ", to: []) == nil, "nothing to add")
check(WiFiNames.clean("a\nb") == nil, "one line")
check(WiFiNames.clean(String(repeating: "a", count: 32)) != nil, "32 bytes")
check(WiFiNames.clean(String(repeating: "ş", count: 17)) == nil, "34 bytes")
print("network ok")
