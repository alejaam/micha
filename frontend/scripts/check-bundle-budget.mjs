// Fails the build if the initial JS (entry chunk referenced by dist/index.html) exceeds the budget.
import { readFileSync } from 'node:fs'
import { gzipSync } from 'node:zlib'
import { pathToFileURL } from 'node:url'

export const BUDGET_GZIP_KB = 110

export function entryGzipKB(distDir = 'dist') {
    const html = readFileSync(`${distDir}/index.html`, 'utf8')
    const m = html.match(/<script[^>]+src="\/?([^"]+\.js)"/)
    if (!m) throw new Error('entry script not found in index.html')
    return gzipSync(readFileSync(`${distDir}/${m[1]}`)).length / 1024
}

if (import.meta.url === pathToFileURL(process.argv[1]).href) {
    const kb = entryGzipKB()
    console.log(`initial bundle: ${kb.toFixed(2)} kB gzip (budget ${BUDGET_GZIP_KB} kB)`)
    if (kb > BUDGET_GZIP_KB) {
        console.error('Bundle budget exceeded')
        process.exit(1)
    }
}
