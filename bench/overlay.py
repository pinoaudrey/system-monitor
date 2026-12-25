import sys
r=sys.argv[1]+'/Sources/SysHUD/'
def sub(f,a,b):
    s=open(r+f).read(); assert s.count(a)==1; open(r+f,'w').write(s.replace(a,b))
sub('Entry.swift','        DispatchQueue.main.async {','        if CommandLine.arguments.contains("--bench") { Bench.run(); return }\n        DispatchQueue.main.async {')
sub('Monitor.swift','    init() {\n','    init() {\n        defer { Live.start(self) }\n')
sub('HUDView.swift','        VStack(alignment: .leading, spacing: 10) {','        let _ = Live.body(monitor)\n        VStack(alignment: .leading, spacing: 10) {')
