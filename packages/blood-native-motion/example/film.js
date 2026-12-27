
import { Asset } from 'expo-asset'
services.add('cinema', {
  async film() {
    const clip = await Asset.fromModule(require('./Phase.mp4')).downloadAsync()
    return [{ uri: clip.localUri || clip.uri }, false]
  },
})
