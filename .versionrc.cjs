const moduleVersion = /^([ \t]*ModuleVersion[ \t]*=[ \t]*')(\d+\.\d+\.\d+)('[ \t]*)(?=\r?$)/gm;

function getVersionEntry(contents) {
  const entries = [...contents.matchAll(moduleVersion)];
  if (entries.length !== 1) {
    throw new Error('Expected exactly one three-part ModuleVersion assignment.');
  }
  return entries[0];
}

const manifest = {
  filename: 'PrinterExorcism.psd1',
  updater: {
    readVersion(contents) {
      return getVersionEntry(contents)[2];
    },
    writeVersion(contents, version) {
      if (!/^\d+\.\d+\.\d+$/.test(version)) {
        throw new Error('PowerShell ModuleVersion requires a three-part numeric version.');
      }
      const [line, prefix, , suffix] = getVersionEntry(contents);
      return contents.replace(line, `${prefix}${version}${suffix}`);
    },
  },
};

module.exports = {
  packageFiles: [manifest],
  bumpFiles: [manifest, 'package.json', 'package-lock.json'],
  releaseCommitMessageFormat: 'chore(release): publish {{currentTag}}',
  types: [
    { type: 'feat', section: 'Features' },
    { type: 'fix', section: 'Bug Fixes' },
    { type: 'perf', section: 'Performance Improvements' },
    { type: 'docs', section: 'Documentation', effect: 'changelog' },
    // Older changelog presets use the boolean hidden flag.
    { type: 'refactor', section: 'Refactor', effect: 'hidden', hidden: true },
    { type: 'build', section: 'Build', effect: 'hidden', hidden: true },
    { type: 'ci', section: 'Continuous Integration',
      effect: 'hidden', hidden: true },
    { type: 'chore', section: 'Maintenance', effect: 'hidden', hidden: true },
    { type: 'style', section: 'Code Style', effect: 'hidden', hidden: true },
    { type: 'test', section: 'Tests', effect: 'hidden', hidden: true },
  ],
};
