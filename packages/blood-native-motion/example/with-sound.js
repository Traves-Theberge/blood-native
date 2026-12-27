import { createAudioPlayer } from 'expo-audio'
import { services } from 'blood-native'
import { motionService } from 'blood-native-motion'
import 'blood-native/entry'

const sounds = Array.from({ length: 4 }, () => createAudioPlayer(require('./hit.wav')))
services.add(
  'motion',
  motionService(async (index) => {
    const player = sounds[index]
    await player.seekTo(0)
    player.play()
  }),
)
