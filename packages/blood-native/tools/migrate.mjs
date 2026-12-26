import { execFileSync } from 'node:child_process'
import { existsSync, realpathSync } from 'node:fs'
import { isAbsolute, join, relative, resolve, sep } from 'node:path'
import { openProject } from './project.mjs'
import { findBlood } from './toolchain.mjs'

export function migrate({ project, from, to, pass, apply }) {
  const version = /^\d+\.\d+\.\d+$/
  if (pass !== undefined ? (from !== undefined || to !== undefined || !/^[a-z][a-z-]*$/.test(pass)) :
    (!version.test(from) || !version.test(to) || from === to)) {
    throw new Error('Choose --from and --to with different versions, or one --pass name.')
  }
  const root = realpathSync(project)
  const { app } = openProject(root)
  const dir = relative(root, realpathSync(app))
  if (!dir || isAbsolute(dir) || dir.split(sep).some(part => part.startsWith('.') || part === 'node_modules') || realpathSync(app) !== app) {
    throw new Error('Choose a source folder inside the app without symlinks.')
  }
  if (!existsSync(join(root, 'workspace.blood'))) throw new Error('Run blood-native sync in the app first.')
  const blood = resolve(findBlood())
  const options = { cwd: root, env: { ...process.env, BLOOD_TOOLCHAIN: 'local' } }
  const installed = execFileSync(blood, ['--version'], { ...options, encoding: 'utf8' }).trim().split(/\s+/)[1]
  if (to && installed !== to) throw new Error('Set BLOOD to the ' + to + ' compiler. Found ' + installed + '.')
  const args = pass ? ['--pass', pass] : ['--from', from, '--to', to]
  execFileSync(blood, ['rewrite', ...args, '--in', dir, ...(apply ? ['--apply'] : [])], { ...options, stdio: 'inherit' })
}
