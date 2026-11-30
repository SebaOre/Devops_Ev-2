"""Execute the authorized EP3 teardown and retain scoped AWS API evidence."""
from concurrent.futures import ThreadPoolExecutor
from datetime import datetime, timezone
import hashlib
import json
import os
from pathlib import Path
import subprocess
import sys
import time

ROOT = Path(__file__).parent / 'Devops_Ev-2'
HISTORY = json.loads((ROOT / 'docs/evidencias/EP3/2026-11-30/infraestructura.json').read_text())
CLUSTER = 'devops-ep3'
REGION = 'us-east-1'
ACCOUNT = '431002671892'
VPC = HISTORY['cluster']['vpc']['vpcId']
DIRECTORY = ROOT / 'docs/evidencias/EP3/limpieza' / datetime.now(timezone.utc).strftime('%Y%m%dT%H%M%SZ')
if sys.argv[1:] == ['--resume']:
    DIRECTORY = ROOT / 'docs/evidencias/EP3/limpieza/20261130T202647Z'
REPOSITORIES = ['devops-ep3/usuarios', 'devops-ep3/estadisticas']
STACK_NAMES = ['eksctl-devops-ep3-cluster', 'eksctl-devops-ep3-nodegroup-workers']
VOLUME_IDS = set()
STACK_IDS = set()
os.environ['AWS_PAGER'] = ''
sys.stdout.reconfigure(encoding='utf-8', errors='replace')
os.environ['AWS_EC2_METADATA_DISABLED'] = 'true'
os.environ['AWS_REGION'] = REGION
os.environ['AWS_DEFAULT_REGION'] = REGION
os.environ['KUBECONFIG'] = str(ROOT / 'tmp/ep3/kubeconfig')
os.environ['PATH'] = os.pathsep.join([
    str(ROOT.parent / 'tools/eksctl'), str(ROOT.parent / 'tools/istioctl'),
    os.environ['PATH'],
])


def stamp():
    return datetime.now(timezone.utc).isoformat()


def cli(args, timeout=90):
    return subprocess.run(args, cwd=ROOT, capture_output=True, text=True,
                          encoding='utf-8', errors='replace', timeout=timeout)


def aws(service, operation, *args, missing=()):
    command = ['aws', service, operation, *args, '--region', REGION, '--output', 'json', '--no-cli-pager']
    result = cli(command)
    if result.returncode:
        if any(f'({code})' in result.stderr for code in missing):
            return None
        raise RuntimeError(f'{service} {operation}: {result.stderr.strip()}')
    return json.loads(result.stdout) if result.stdout.strip() else {}


def save(name, value):
    (DIRECTORY / name).write_text(json.dumps(value, indent=2, ensure_ascii=False) + '\n', encoding='utf-8')


def belongs(tags):
    return any((tag.get('Key') == f'kubernetes.io/cluster/{CLUSTER}') or
               (tag.get('Key') in ['eks:cluster-name', 'alpha.eksctl.io/cluster-name'] and
                tag.get('Value') == CLUSTER) for tag in tags or [])


def inventory():
    identity = aws('sts', 'get-caller-identity')
    if identity['Account'] != ACCOUNT:
        raise RuntimeError('La cuenta de AWS no corresponde al despliegue documentado.')
    calls = {
        'cluster': lambda: aws('eks', 'describe-cluster', '--name', CLUSTER, missing=('ResourceNotFoundException',)),
        'vpc': lambda: aws('ec2', 'describe-vpcs', '--vpc-ids', VPC, missing=('InvalidVpcID.NotFound',)),
        'instances': lambda: aws('ec2', 'describe-instances', '--filters', f'Name=vpc-id,Values={VPC}'),
        'volumes': lambda: aws('ec2', 'describe-volumes'),
        'classic_lbs': lambda: aws('elb', 'describe-load-balancers'),
        'v2_lbs': lambda: aws('elbv2', 'describe-load-balancers'),
        'interfaces': lambda: aws('ec2', 'describe-network-interfaces', '--filters', f'Name=vpc-id,Values={VPC}'),
        'nat': lambda: aws('ec2', 'describe-nat-gateways', '--filter', f'Name=vpc-id,Values={VPC}'),
        'stacks': lambda: aws('cloudformation', 'list-stacks'),
        'repos': lambda: aws('ecr', 'describe-repositories'),
        'dashboards': lambda: aws('cloudwatch', 'list-dashboards', '--dashboard-name-prefix', f'DevOps-EP3-{CLUSTER}'),
        'container_logs': lambda: aws('logs', 'describe-log-groups', '--log-group-name-prefix', f'/aws/containerinsights/{CLUSTER}/'),
        'eks_logs': lambda: aws('logs', 'describe-log-groups', '--log-group-name-prefix', f'/aws/eks/{CLUSTER}/'),
    }
    with ThreadPoolExecutor(max_workers=6) as pool:
        futures = {key: pool.submit(call) for key, call in calls.items()}
        data = {key: future.result() for key, future in futures.items()}
    cluster = data['cluster']['cluster'] if data['cluster'] else None
    if cluster and cluster['resourcesVpcConfig']['vpcId'] != VPC:
        raise RuntimeError('La VPC actual no coincide con la evidencia original; no se autoriza borrar otra VPC.')
    instances = [i for r in data['instances']['Reservations'] for i in r['Instances']]
    for instance in instances:
        VOLUME_IDS.update(m['Ebs']['VolumeId'] for m in instance.get('BlockDeviceMappings', []) if 'Ebs' in m)
    volumes = [v for v in data['volumes']['Volumes'] if v['VolumeId'] in VOLUME_IDS or belongs(v.get('Tags'))]
    VOLUME_IDS.update(v['VolumeId'] for v in volumes)
    stacks = [s for s in data['stacks']['StackSummaries'] if s['StackName'] in STACK_NAMES]
    if STACK_IDS:
        stacks = [s for s in stacks if s['StackId'] in STACK_IDS]
    else:
        stacks = [s for s in stacks if s['StackStatus'] != 'DELETE_COMPLETE']
        STACK_IDS.update(s['StackId'] for s in stacks)
    report = {
        'timestamp_utc': stamp(), 'account': identity['Account'], 'region': REGION,
        'scope': {'cluster': CLUSTER, 'vpc_id': VPC, 'volume_ids': sorted(VOLUME_IDS), 'stack_ids': sorted(STACK_IDS)},
        'cluster': None if not cluster else {'name': cluster['name'], 'status': cluster['status'], 'arn': cluster['arn']},
        'vpcs': [] if not data['vpc'] else data['vpc']['Vpcs'],
        'instances': [{'id': i['InstanceId'], 'state': i['State']['Name'], 'vpc': i.get('VpcId'),
                       'block_devices': i.get('BlockDeviceMappings', [])} for i in instances],
        'volumes': [{'id': v['VolumeId'], 'state': v['State'], 'size_gb': v['Size'], 'attachments': v['Attachments']} for v in volumes],
        'classic_load_balancers': [v for v in data['classic_lbs']['LoadBalancerDescriptions'] if v.get('VPCId') == VPC],
        'v2_load_balancers': [v for v in data['v2_lbs']['LoadBalancers'] if v.get('VpcId') == VPC],
        'network_interfaces': data['interfaces']['NetworkInterfaces'],
        'nat_gateways': data['nat']['NatGateways'],
        'stacks': stacks,
        'repositories': [v for v in data['repos']['repositories'] if v['repositoryName'] in REPOSITORIES],
        'dashboards': [v for v in data['dashboards']['DashboardEntries'] if v['DashboardName'] == f'DevOps-EP3-{CLUSTER}'],
        'log_groups': data['container_logs']['logGroups'] + data['eks_logs']['logGroups'],
    }
    return report


def execute(command, timeout=600):
    print(f'[{stamp()}] Ejecutando: ' + ' '.join(command), flush=True)
    with subprocess.Popen(command, cwd=ROOT, stdout=subprocess.PIPE, stderr=subprocess.STDOUT,
                          text=True, encoding='utf-8', errors='replace') as process:
        for line in process.stdout:
            print(line, end='', flush=True)
        code = process.wait(timeout=timeout)
    if code:
        raise RuntimeError(f'Comando finalizo con codigo {code}: {command[0]}')


def outstanding(report):
    return {
        'eks': bool(report['cluster']),
        'vpc': len(report['vpcs']),
        'instances_active': sum(i['state'] not in ['terminated'] for i in report['instances']),
        'ebs_volumes': len(report['volumes']),
        'classic_load_balancers': len(report['classic_load_balancers']),
        'v2_load_balancers': len(report['v2_load_balancers']),
        'network_interfaces': len(report['network_interfaces']),
        'nat_gateways_active': sum(n['State'] != 'deleted' for n in report['nat_gateways']),
        'stacks_not_deleted': sum(s['StackStatus'] != 'DELETE_COMPLETE' for s in report['stacks']),
        'ecr_repositories': len(report['repositories']),
        'dashboards': len(report['dashboards']),
        'log_groups': len(report['log_groups']),
    }


def main():
    if sys.argv[1:] not in [['--execute'], ['--resume']]:
        raise SystemExit('Usar --execute para la limpieza autorizada de devops-ep3.')
    # Verify credentials before creating an evidence directory or mutating AWS.
    if aws('sts', 'get-caller-identity')['Account'] != ACCOUNT:
        raise RuntimeError('Cuenta AWS incorrecta.')
    resume = sys.argv[1:] == ['--resume']
    if resume:
        original = json.loads((DIRECTORY / 'antes.json').read_text(encoding='utf-8'))
        assert original['account'] == ACCOUNT and original['scope']['vpc_id'] == VPC
        VOLUME_IDS.update(original['scope']['volume_ids'])
        STACK_IDS.update(original['scope']['stack_ids'])
    else:
        DIRECTORY.mkdir(parents=True, exist_ok=False)
    print(f'[{stamp()}] Evidencias: {DIRECTORY}', flush=True)
    before = inventory()
    save('reanudacion.json' if resume else 'antes.json', before)
    print('Inventario inicial: ' + json.dumps(outstanding(before)), flush=True)
    if before['cluster']:
        execute(['kubectl', '-n', CLUSTER, 'delete', 'deployment', 'generador-trafico', '--ignore-not-found=true'])
        execute(['kubectl', 'delete', 'namespace', CLUSTER, '--ignore-not-found=true', '--wait=true', '--timeout=300s'])
        execute(['kubectl', 'delete', 'namespace', 'amazon-cloudwatch', '--ignore-not-found=true', '--wait=true', '--timeout=300s'])
        # Deleting services through Kubernetes releases their Classic ELBs before EKS.
        execute(['kubectl', '-n', 'istio-system', 'delete', 'service', 'kiali', 'istio-ingressgateway',
                 '--ignore-not-found=true', '--wait=true', '--timeout=600s'], timeout=660)
        execute(['kubectl', 'delete', 'namespace', 'istio-system', '--ignore-not-found=true', '--wait=true', '--timeout=300s'])
    print(f'[{stamp()}] Retirando dashboard y repositorios exclusivos de la EP3.', flush=True)
    aws('cloudwatch', 'delete-dashboards', '--dashboard-names', f'DevOps-EP3-{CLUSTER}')
    for repository in before['repositories']:
        aws('ecr', 'delete-repository', '--repository-name', repository['repositoryName'], '--force',
            missing=('RepositoryNotFoundException',))
    if before['cluster'] or any(s['StackStatus'] != 'DELETE_COMPLETE' for s in before['stacks']):
        execute(['eksctl', 'delete', 'cluster', '--name', CLUSTER, '--region', REGION, '--wait'], timeout=3600)
    print(f'[{stamp()}] Retirando logs del proyecto despues de detener agentes y nodos.', flush=True)
    for group in before['log_groups']:
        aws('logs', 'delete-log-group', '--log-group-name', group['logGroupName'], missing=('ResourceNotFoundException',))
    after = inventory()
    remaining = outstanding(after)
    save('despues.json', after)
    summary = {'timestamp_utc': stamp(), 'status': 'passed' if not any(remaining.values()) else 'incomplete',
               'scope': after['scope'], 'remaining': remaining,
               'retained': ['Roles IAM preexistentes del Learner Lab', 'Evidencias locales y repositorio GitHub']}
    save('resultado.json', summary)
    print(json.dumps(summary, indent=2, ensure_ascii=False), flush=True)
    if summary['status'] != 'passed':
        raise RuntimeError('La verificacion encontro recursos pendientes; consultar despues.json.')
    print(f'[{stamp()}] Limpieza verificada por API. No se modificaron recursos ajenos al proyecto.', flush=True)


if __name__ == '__main__':
    try:
        main()
    except Exception as error:
        print(f'[{stamp()}] ERROR: {type(error).__name__}: {error}', flush=True)
        if DIRECTORY.exists():
            save('error.json', {'timestamp_utc': stamp(), 'error': str(error), 'status': 'incomplete'})
        raise SystemExit(1)
