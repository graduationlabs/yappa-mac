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
}
