import { Asset } from "expo-asset"
import { requireOptionalNativeModule } from 'expo'
import { services } from 'blood-native'
import { motionService } from 'blood-native-motion'
import 'blood-native/entry'

const hinge = requireOptionalNativeModule('FlightHinge')
const clock = motionService()
services.add('flight', {
  async face() { const img = await Asset.fromModule(require("./face.jpg")).downloadAsync(); return {uri: img.localUri || img.uri} },
  addListener(event, send) {
    let angle = -1
    let reading = false
    return clock.addListener(event, ({ ms }) => {
      if (hinge && !reading) {
        reading = true
        hinge.readAngle().then(value => { angle = value }, () => { angle = -1 }).finally(() => { reading = false })
      }
      send({ ms, angle })
    })
  },
})
