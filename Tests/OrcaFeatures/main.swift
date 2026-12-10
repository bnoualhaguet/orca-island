import Foundation

let steps = Steps()
registerAgentSteps(steps)
registerSlackSteps(steps)
registerScreenSteps(steps)
let features = URL(fileURLWithPath: #filePath).deletingLastPathComponent().appendingPathComponent("features")
exit(runFeatures(in: features, steps: steps, world: { World() }) == 0 ? 0 : 1)
