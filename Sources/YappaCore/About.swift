/// What `yappa about` shows.
public enum About {
    public static let repository = "https://github.com/graduationlabs/yappa-mac"
    public static let website = "https://graduationlabs.co"

    public static let text = """
        Yappa \(Version.current)
        License: MIT
        Repository: \(repository)
        Graduation Labs: \(website)
        """
}
