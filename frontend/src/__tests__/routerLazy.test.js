import { readFileSync } from 'node:fs'
import { describe, expect, it } from 'vitest'

describe('router bundle splitting', () => {
    it('does not statically import pages (except ErrorPage)', () => {
        const src = readFileSync('src/router.jsx', 'utf8')
        const staticPages = [...src.matchAll(/^import .* from '\.\/pages\/(\w+)'/gm)].map((m) => m[1])
        expect(staticPages).toEqual(['ErrorPage'])
    })
})
