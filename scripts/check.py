"""Check contracts across nested stacks without AWS credentials."""
from pathlib import Path
from graphlib import TopologicalSorter
import json
import re
import subprocess
import yaml


class Template(yaml.SafeLoader):
    pass


def intrinsic(loader, name, node):
    if isinstance(node, yaml.ScalarNode):
        return loader.construct_scalar(node)
    return loader.construct_sequence(node)


Template.add_multi_constructor('!', intrinsic)


def read(path):
    return yaml.load(Path(path).read_text(), Loader=Template)


parent = read('master-stack/main.yaml')
stacks = parent['Resources']
children = {}
paths = set()
for name, resource in stacks.items():
    props = resource['Properties']
    path = props['TemplateURL'].split('${Release}/')[1]
    paths.add(Path(path))
    child = children[name] = read(path)
    supplied = set(props['Parameters'])
    required = {k for k, v in child['Parameters'].items() if 'Default' not in v}
    assert required <= supplied, (name, required - supplied)
    assert supplied <= child['Parameters'].keys(), (name, supplied - child['Parameters'].keys())
assert paths == set(Path('.').glob('task*/main.yaml'))

for source, output in re.findall(r'!GetAtt (\w+)\.Outputs\.(\w+)', Path('master-stack/main.yaml').read_text()):
    assert output in children[source]['Outputs'], (source, output)

# ImportValue is resolved inside child templates. The parent still needs a
# dependency path to each exporter, including during reverse-order teardown.
exports = {o['Export']['Name']: name for name, child in children.items()
           for o in child.get('Outputs', {}).values() if 'Export' in o}
dependencies = {}
for name, stack in stacks.items():
    explicit = stack.get('DependsOn', [])
    inputs = stack['Properties']['Parameters'].values()
    implicit = {v.split('.')[0] for v in inputs if '.Outputs.' in str(v)}
    dependencies[name] = set(explicit) | implicit
    assert dependencies[name] <= stacks.keys(), name

ancestors = {}
for name in TopologicalSorter(dependencies).static_order():
    ancestors[name] = set(dependencies[name])
    for dependency in dependencies[name]:
        ancestors[name].update(ancestors[dependency])
    resources = children[name]['Resources']
    def imports(value):
        if isinstance(value, dict):
            if 'Fn::ImportValue' in value:
                yield value['Fn::ImportValue']
            for child in value.values():
                yield from imports(child)
        elif isinstance(value, list):
            for child in value:
                yield from imports(child)
    for key in imports(resources):
        assert key in exports and exports[key] in ancestors[name], (name, key)

web = children['Web']['Resources']
fleet = web['Fleet']['Properties']
assert len(fleet['VPCZoneIdentifier']) == 2
assert all('PrivateSubnet' in str(v) for v in fleet['VPCZoneIdentifier'])
assert stacks['Web']['Properties']['Parameters']['DBEndpoint'] == 'Database.Outputs.DBEndpoint'
assert children['Security']['Resources']['WebSecurityGroup']['Properties']['SecurityGroupIngress'] == [
    {'IpProtocol': 'tcp', 'FromPort': 80, 'ToPort': 80, 'SourceSecurityGroupId': 'AlbSecurityGroup'}]
assert children['Database']['Resources']['DBInstance']['Properties']['PubliclyAccessible'] is False
assert children['Edge']['Resources']['HttpsListener']['Properties']['Port'] == 443
data = web['Launch']['Properties']['LaunchTemplateData']['UserData']['Fn::Base64']
assert 'adminpass="$(secret ' in data
substituted = re.sub(r'\$\{[^}]+\}', 'sample', data)
subprocess.run(['bash', '-n'], input=substituted, text=True, check=True)
archive = substituted.split("<<'SCRIPT'\n")[1].split('\nSCRIPT')[0]
subprocess.run(['bash', '-n'], input=archive, text=True, check=True)

monitoring = children['Monitoring']['Resources']
alarm = monitoring['NoHealthyTargets']['Properties']
assert alarm['MetricName'] == 'HealthyHostCount'
assert {d['Name']: d['Value'] for d in alarm['Dimensions']} == {
    'LoadBalancer': 'AlbFullName', 'TargetGroup': 'TargetFullName'
}
dashboard = json.loads(monitoring['MoodleDashboard']['Properties']['DashboardBody'])
for widget in dashboard['widgets']:
    for namespace, metric, dimension, value in widget['properties']['metrics']:
        expected = {'AWS/EC2': 'AutoScalingGroupName', 'AWS/RDS': 'DBInstanceIdentifier'}
        assert dimension == expected[namespace], metric
assert monitoring['RdsStorageAlarm']['Properties']['Dimensions'][0]['Name'] == 'DBInstanceIdentifier'
print(f'{len(children)} child stack contracts, network boundaries, bootstrap syntax and dashboard metrics passed')

# Keep the disposable classroom small and verify its teardown settings.
demo = read('demo/demo.yaml')['Resources']
assert set(demo) == {'Server', 'WebOnly'}
server = demo['Server']['Properties']
assert server['InstanceType'] == 't3.small'
assert server['CreditSpecification']['CPUCredits'] == 'standard'
assert server['InstanceInitiatedShutdownBehavior'] == 'terminate'
assert '--on-active=110min /usr/bin/systemctl poweroff' in server['UserData']['Fn::Base64']
disk, = server['BlockDeviceMappings']
assert disk['Ebs']['DeleteOnTermination'] and disk['Ebs']['Encrypted']
assert disk['Ebs']['VolumeSize'] == 10
ingress = demo['WebOnly']['Properties']['SecurityGroupIngress']
assert {(r['IpProtocol'], r['FromPort'], r['ToPort']) for r in ingress} == {
    ('tcp', 80, 80), ('tcp', 443, 443)
}
print('Demo resource limits, teardown settings and web ports passed')
