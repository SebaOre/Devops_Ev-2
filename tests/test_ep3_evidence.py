from copy import deepcopy

import pytest

from k8s.scripts import verificar_entrega


def pod(app):
    return {
        "metadata": {"name": f"{app}-pod", "labels": {"app": app}},
        "status": {
            "phase": "Running",
            "containerStatuses": [
                {"name": app, "ready": True},
                {"name": "istio-proxy", "ready": True},
            ],
        },
    }


@pytest.mark.parametrize("items", [[], [pod("usuarios")], [pod("estadisticas")]])
def test_missing_applications_do_not_count_as_complete(monkeypatch, items):
    monkeypatch.setattr(verificar_entrega, "ejecutar_json", lambda *args: {"items": items})
    assert verificar_entrega.pods_por_estado("devops-ep3")[1] is False


def test_both_applications_running_with_sidecars_are_complete(monkeypatch):
    items = [pod("usuarios"), pod("estadisticas")]
    monkeypatch.setattr(verificar_entrega, "ejecutar_json", lambda *args: {"items": items})
    rows, complete = verificar_entrega.pods_por_estado("devops-ep3")
    assert complete is True
    assert all(row["listos"] == "2/2" for row in rows)


@pytest.mark.parametrize("ready", [True, False])
def test_native_sidecars_count_towards_readiness(monkeypatch, ready):
    items = [pod("usuarios"), pod("estadisticas")]
    for item in items:
        sidecar = item["status"]["containerStatuses"].pop()
        sidecar["ready"] = ready
        item["spec"] = {"initContainers": [
            {"name": "istio-init"},
            {"name": "istio-proxy", "restartPolicy": "Always"},
        ]}
        item["status"]["initContainerStatuses"] = [
            {"name": "istio-init", "ready": True}, sidecar,
        ]
    monkeypatch.setattr(verificar_entrega, "ejecutar_json", lambda *args: {"items": items})
    rows, complete = verificar_entrega.pods_por_estado("devops-ep3")
    assert complete is ready
    assert all(row["listos"] == ("2/2" if ready else "1/2") for row in rows)


@pytest.mark.parametrize("failure", ["unready", "pending", "no_sidecar", "terminating"])
def test_incomplete_pod_is_not_accepted(monkeypatch, failure):
    items = [pod("usuarios"), pod("estadisticas")]
    changed = deepcopy(items[0])
    if failure == "unready":
        changed["status"]["containerStatuses"][1]["ready"] = False
    elif failure == "pending":
        changed["status"]["phase"] = "Pending"
    elif failure == "no_sidecar":
        changed["status"]["containerStatuses"][1]["name"] = "another-container"
    else:
        changed["metadata"]["deletionTimestamp"] = "2026-11-30T00:00:00Z"
    items[0] = changed
    monkeypatch.setattr(verificar_entrega, "ejecutar_json", lambda *args: {"items": items})
    assert verificar_entrega.pods_por_estado("devops-ep3")[1] is False
