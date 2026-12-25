/// Decides whether anyone can see the menu bar at all.
public enum DisplayActivity {
    /// False only when every online display sleeps. An empty list means the
    /// display state is unknown (or the Mac is headless), so sampling goes on.
    public static func canShowLabel(displaysAsleep: [Bool]) -> Bool {
        displaysAsleep.isEmpty || displaysAsleep.contains(false)
    }
}
