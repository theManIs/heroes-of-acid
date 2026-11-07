"""200: здание города по картинке → статичная модель Tripo (без рига). Оплаченная задача пишется до ожидания.

Usage: .venv/bin/python pipelines/town-chatgpt-tripo/building.py <имя>
Вход: town/buildings/<имя>/concept.png. Выход: town/buildings/<имя>/model.glb, состояние state.json.
"""
import asyncio
import json
import sys
from pathlib import Path

sys.path.insert(0, str(Path(__file__).resolve().parents[1] / 'creature-tripo-mixamo'))
from tripo3d import TripoClient
from tripo3d.models import TaskStatus
from stage2 import ROOT, MODEL_VERSION, load_key

FACE_LIMIT = 20000


async def main(name):
    out = ROOT / 'town' / 'buildings' / name
    path = out / 'state.json'
    state = json.loads(path.read_text()) if path.exists() else {}
    async with TripoClient(api_key=load_key()) as client:
        if 'model' not in state:
            state['balance_before'] = (await client.get_balance()).balance
            state['model'] = {'task_id': await client.image_to_model(
                image=str(out / 'concept.png'), model_version=MODEL_VERSION,
                face_limit=FACE_LIMIT, texture_quality='detailed')}
            path.write_text(json.dumps(state, indent=2))
        task_id = state['model']['task_id']
        print('building', task_id, flush=True)
        task = await client.wait_for_task(task_id, verbose=False)
        state['model']['status'] = task.status.value
        path.write_text(json.dumps(state, indent=2))
        if task.status != TaskStatus.SUCCESS:
            raise RuntimeError(f'{task.status.value}: {task.error_msg}')
        target = out / 'model.glb'
        if not target.exists():
            # Среди файлов задачи есть и превью PNG: берём именно модель .glb (stage2.fetch брал первый попавшийся).
            files = await client.download_task_models(await client.get_task(task_id), str(out))
            print('files', files, flush=True)
            glb = next(Path(p) for p in files.values() if p and str(p).endswith('.glb'))
            glb.rename(target)
        state['balance_after'] = (await client.get_balance()).balance
        path.write_text(json.dumps(state, indent=2))
        print('saved', state['balance_before'], '->', state['balance_after'], flush=True)


if __name__ == '__main__':
    asyncio.run(main(sys.argv[1]))
