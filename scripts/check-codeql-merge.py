"""Check that GitHub's CodeQL merger preserved every platform's Swift findings."""
import argparse
from collections import Counter
import json
from pathlib import Path


def report(path):
    [run] = json.loads(path.read_text())['runs']
    driver = run['tool']['driver']
    if (driver['name'] != 'CodeQL' or run['automationDetails']['id'] != '/language:swift/'
            or 'incrementalMode' in run.get('properties', {})):
        raise ValueError(f'Expected a full CodeQL Swift report in {path}')
    invocations = run['invocations']
    if not invocations or not all(item.get('executionSuccessful') is True for item in invocations):
        raise ValueError(f'Unsuccessful Swift analysis in {path}')
    findings = Counter()
    for result in run['results']:
        locations = []
        for location in result.get('locations', []):
            physical = location.get('physicalLocation', {})
            artifact = physical.get('artifactLocation', {})
            if 'index' in artifact:
                artifact = run['artifacts'][artifact['index']]['location']
            locations.append([artifact.get('uriBaseId'), artifact.get('uri'), physical.get('region', {})])
        identity = [result['ruleId'], locations, result.get('partialFingerprints', {}), result.get('message', {})]
        findings[json.dumps(identity, sort_keys=True)] += 1
    return driver['semanticVersion'], len(invocations), findings


def verify(merged, inputs):
    if len(set(inputs)) != len(inputs):
        raise ValueError('Swift platform reports must use distinct inputs')
    version, invocations, findings = report(merged)
    expected = Counter()
    count = 0
    for path in inputs:
        source_version, source_invocations, source_findings = report(path)
        if source_version != version:
            raise ValueError(f'CodeQL version differs in {path}')
        count += source_invocations
        expected.update(source_findings)
    if count != invocations or expected != findings:
        raise ValueError('Merged Swift report differs from its verified invocations or findings')
    print(f'Verified {invocations} Swift invocations, {len(findings)} distinct findings and {sum(findings.values())} result rows')


if __name__ == '__main__':
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument('merged', type=Path)
    parser.add_argument('inputs', type=Path, nargs=3)
    args = parser.parse_args()
    verify(args.merged, args.inputs)
