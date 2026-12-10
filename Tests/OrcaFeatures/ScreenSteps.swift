import OrcaCore

func registerScreenSteps(_ s: Steps) {
    s.on(#"a MacBook screen "(.*)" with a notch and an external screen "(.*)""#) { w, g in
        w.screens = [ScreenInfo(name: g[0], hasNotch: true), ScreenInfo(name: g[1], hasNotch: false)]
    }
    s.on(#"the island screen is set to "(.*)""#) { w, g in w.chosenScreen = g[0] }
    s.on(#"the island sits on "(.*)""#) { w, g in
        try check(ScreenChoice.index(of: w.screens, chosen: w.chosenScreen).map { w.screens[$0].name }, g[0], "island screen")
    }
}
