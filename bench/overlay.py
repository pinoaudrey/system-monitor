import sys
r=sys.argv[1]+'/Sources/SysHUD/'
def sub(f,a,b):
    s=open(r+f).read(); assert s.count(a)==1; open(r+f,'w').write(s.replace(a,b))
sub('Entry.swift','        DispatchQueue.main.async {','        if CommandLine.arguments.contains("--bench") { Bench.run(); return }\n        DispatchQueue.main.async {')
sub('Monitor.swift','    init() {\n','    init() {\n        defer { Live.start(self); Var.start() }\n')
sub('HUDView.swift','        VStack(alignment: .leading, spacing: 10) {','        let _ = Live.body(monitor)\n        VStack(alignment: .leading, spacing: 10) {')
sub('Monitor.swift','        labelModel.image = MenuBarLabel.image(title: state.title, hot: state.hot)','        if let i = Var.image(title: state.title, hot: state.hot) { labelModel.image = i }')
sub('Monitor.swift','    private func tick() {\n','    private func tick() {\n        if Var.v == "paused" { return }\n')
sub('Monitor.swift','    private func probeIfNeeded() {\n','    private func probeIfNeeded() {\n        if Var.v == "noprobe" { return }\n')
