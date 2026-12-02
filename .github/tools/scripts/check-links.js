#!/usr/bin/env node
/**
 * Link Checker — checks all internal href and src links in docs/*.html.
 * Pass --external to also verify external http(s) links using .github/linters/.mlc-config.json.
 * Exits with code 1 if broken links are found (used in CI).
 */

const fs = require('fs');
const path = require('path');

const docsDir = path.join(__dirname, '../../../docs');
const mlcConfigPath = path.join(__dirname, '../../linters/.mlc-config.json');
const checkExternal = process.argv.includes('--external');

function loadMlcConfig() {
  try {
    return JSON.parse(fs.readFileSync(mlcConfigPath, 'utf8'));
  } catch {
    return { ignorePatterns: [], timeout: '10s', aliveStatusCodes: [200, 206, 403, 429] };
  }
}

function parseTimeoutMs(timeoutStr) {
  if (typeof timeoutStr === 'number') return timeoutStr;
  const match = String(timeoutStr || '10s').match(/^(\d+)(ms|s|m)?$/i);
  if (!match) return 10000;
  const value = Number(match[1]);
  const unit = (match[2] || 's').toLowerCase();
  if (unit === 'ms') return value;
  if (unit === 'm') return value * 60000;
  return value * 1000;
}

async function checkExternalUrl(url, timeoutMs, aliveCodes) {
  const headers = { 'User-Agent': 'EU-AI-Act-Toolkit-LinkChecker/1.0 (+https://github.com/artemhobotun/EU-AI-Act-Toolkit)' };
  for (const method of ['HEAD', 'GET']) {
    try {
      const res = await fetch(url, {
        method,
        headers,
        redirect: 'follow',
        signal: AbortSignal.timeout(timeoutMs),
      });
      if (res.status < 400 || aliveCodes.has(res.status)) {
        return { ok: true, status: res.status };
      }
      if (method === 'HEAD' && (res.status === 405 || res.status === 501)) {
        continue;
      }
      return { ok: false, status: res.status };
    } catch (err) {
      if (method === 'HEAD') continue;
      return { ok: false, error: err.message };
    }
  }
  return { ok: false, error: 'Request failed' };
}

async function main() {
  let broken = 0;
  let checked = 0;
  const externalMap = new Map(); // url -> Set<file>

  const htmlFiles = fs.readdirSync(docsDir).filter(f => f.endsWith('.html'));

  for (const file of htmlFiles) {
    const fullPath = path.join(docsDir, file);
    const content = fs.readFileSync(fullPath, 'utf8');

    const hrefMatches = [...content.matchAll(/href="([^"#]+)"/g)];
    const srcMatches = [...content.matchAll(/src="([^"]+)"/g)];
    const allLinks = [...hrefMatches, ...srcMatches].map(m => m[1]);

    for (const link of allLinks) {
      if (link.startsWith('data:') || link.startsWith('mailto:') || link.startsWith('javascript:')) continue;

      if (link.startsWith('http://') || link.startsWith('https://')) {
        if (checkExternal) {
          if (!externalMap.has(link)) externalMap.set(link, new Set());
          externalMap.get(link).add(file);
        }
        continue;
      }

      const resolved = path.resolve(docsDir, link.split('?')[0]);
      checked++;
      if (!fs.existsSync(resolved)) {
        console.error(`❌ BROKEN: [${file}] → ${link}`);
        broken++;
      }
    }
  }

  console.log(`\n🔍 Checked ${checked} internal links across ${htmlFiles.length} HTML files.`);

  if (checkExternal) {
    const config = loadMlcConfig();
    const ignoreRegexes = (config.ignorePatterns || []).map(p => new RegExp(p.pattern));
    const timeoutMs = parseTimeoutMs(config.timeout);
    const aliveCodes = new Set(config.aliveStatusCodes || [200, 206, 403, 429]);

    let extChecked = 0;
    let extIgnored = 0;
    let extBroken = 0;

    for (const [url, files] of externalMap.entries()) {
      if (ignoreRegexes.some(rx => rx.test(url))) {
        extIgnored++;
        continue;
      }
      extChecked++;
      const result = await checkExternalUrl(url, timeoutMs, aliveCodes);
      if (!result.ok) {
        const fileList = [...files].join(', ');
        const detail = result.status ? `HTTP ${result.status}` : result.error;
        console.error(`❌ EXTERNAL BROKEN: [${fileList}] → ${url} (${detail})`);
        extBroken++;
      }
    }

    console.log(`🌐 Checked ${extChecked} external links in HTML files (${extIgnored} ignored via .mlc-config.json).`);
    broken += extBroken;
  }

  if (broken > 0) {
    console.error(`\n❌ ${broken} broken link(s) found. Fix them before deploying!\n`);
    process.exit(1);
  } else {
    console.log(`✅ All links are valid!\n`);
    process.exit(0);
  }
}

main();
