// The tunnel's "tx" is the apps' upload and "rx" their download. Run with tools/check-traffic.sh.
import Foundation

let reply = Data(#"{"txBytes":10,"rxBytes":2000,"txPackets":1,"rxPackets":2}"#.utf8)
precondition(Traffic(reply: reply) == Traffic(downloaded: 2000, uploaded: 10))
precondition(Traffic(reply: Data(#"{"txBytes":10}"#.utf8)) == nil)
precondition(Traffic(reply: Data()) == nil)
print("traffic ok")
