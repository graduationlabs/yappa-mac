/// What `yappa about` shows.
public enum About {
    public static let repository = "https://github.com/graduationlabs/yappa-mac"
    public static let website = "https://graduationlabs.co"
    /// Behind the app's name in Settings.
    public static let easterEgg = "https://youtu.be/HFuK4u7y-sA?t=2"

    public static let text = """
        Yappa \(Version.current)
        License: MIT
        Repository: \(repository)
        Graduation Labs: \(website)
        """

    public static let privacyText = """
        Privacy

        Yappa runs locally on your Mac. Nothing you say or record leaves your device — there are no accounts, no telemetry, and no analytics.

        No internet connection is required, except when you choose to download speech or cleanup models (for example, from Hugging Face).

        Full policy: https://graduationlabs.co/datenschutz

        Warranty & Liability (MIT License)

        THE SOFTWARE IS PROVIDED "AS IS", WITHOUT WARRANTY OF ANY KIND, EXPRESS OR IMPLIED, INCLUDING BUT NOT LIMITED TO THE WARRANTIES OF MERCHANTABILITY, FITNESS FOR A PARTICULAR PURPOSE AND NONINFRINGEMENT. IN NO EVENT SHALL THE AUTHORS OR COPYRIGHT HOLDERS BE LIABLE FOR ANY CLAIM, DAMAGES OR OTHER LIABILITY, WHETHER IN AN ACTION OF CONTRACT, TORT OR OTHERWISE, ARISING FROM, OUT OF OR IN CONNECTION WITH THE SOFTWARE OR THE USE OR OTHER DEALINGS IN THE SOFTWARE.
        """
}
