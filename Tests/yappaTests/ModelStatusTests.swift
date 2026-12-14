import Testing
import YappaCore

@Test func modelStatusSaysHowFarItIs() {
    #expect(ModelStatus.downloading(0.429).text == "Downloading… 42%")
    #expect(ModelStatus.downloading(2).text == "Downloading… 100%")
    #expect(ModelStatus.preparing.isNews)
    #expect(!ModelStatus.ready.isNews)
}
