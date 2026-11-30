"""Verify work menus and full portrait commits in an isolated librime session."""
import argparse
import hashlib
import json
import tempfile
import os
from pathlib import Path

from engine_test import Engine, ID, I, ROOT


def query(engine, code):
    engine.reset()
    for letter in code:
        engine.key(letter)
    return engine.candidates()


def select(engine, code, label, expected):
    page, last = query(engine, code)
    while True:
        for index, candidate in enumerate(page, 1):
            if candidate['text'] == expected:
                assert candidate['comment'].startswith(label), candidate
                assert engine.key(str(index))
                assert engine.commit() == expected
                return
        assert not last, (code, expected)
        engine.key('=')
        page, last = engine.candidates()


def check_portraits(engine, code, person):
    scenes, results = set(), set()
    candidate_index = 0 if person == 'an adult man' else 1
    for attempt in range(60):
        menu, _ = query(engine, code)
        assert [item['text'] for item in menu[:2]] == ['随机男性', '随机女性']
        assert not any(item['text'].startswith('An editorial photograph') for item in menu)
        if attempt % 3 == 0:
            assert engine.key(0xff1b) and engine.commit() is None
            query(engine, code)
        if attempt % 3 == 1:
            assert engine.call('select_candidate_on_current_page', I, [ID, ID], engine.sid, candidate_index)
        else:
            assert engine.key(' ' if candidate_index == 0 else '2')
        text = engine.commit()
        assert text.startswith(f'An editorial photograph of {person} with ')
        assert ', wearing ' in text and '; ' in text and text.endswith(' lens.')
        scene, framing = text.split('The setting is ', 1)[1].split('Compose the shot', 1)
        location = scene.split('. ', 1)[0]
        if 'quiet cafe' in location:
            assert 'is seated' in scene and 'seated ' in framing
        if 'cool evening' in location:
            assert 'coat' in text or 'jacket' in text
        if 'summer courtyard' in location:
            assert 'linen' in text or 'cotton' in text
        scenes.add(location)
        results.add(text)
    assert len(scenes) == 5 and len(results) > 30
    return {'draws': 60, 'distinct': len(results), 'scenes': len(scenes), 'sample': min(results)}


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument('--output-dir', type=Path, required=True)
    output = parser.parse_args().output_dir.resolve()
    output.mkdir(parents=True, exist_ok=True)
    with tempfile.TemporaryDirectory(prefix='ime-work-portraits-') as temporary:
        os.environ.update(BOORU_TEST_USER=temporary, BOORU_TEST_LOG=str(output),
                          BOORU_TEST_SOURCE=str(ROOT / 'rime'))
        engine = Engine()
        try:
            assert query(engine, 'mingrifangzhou')[0][0]['text'] == 'arknights, '
            assert all('作品角色' not in item['comment'] for item in query(engine, 'mingrifangzho')[0])
            cases = [
                ('mingrifangzhou', '凯尔希〔作品角色〕', r"kal'tsit_\(arknights\), "),
                ('mingrifangzhou', '斯卡蒂〔作品角色〕', r'skadi_\(arknights\), '),
                ('mingrifangzhouzhongmodi', '汤汤〔作品角色〕', r'tangtang_\(arknights\), '),
                ('bilandangan', '砂狼白子〔作品角色〕', r'shiroko_\(blue_archive\), '),
                ('weilandangan', '砂狼白子〔作品角色〕', r'shiroko_\(blue_archive\), '),
                ('yuanshen', '甘雨〔作品角色〕', r'ganyu_\(genshin_impact\), '),
                ('kaierxi', '凯尔希', r"kal'tsit_\(arknights\), "),
                ('baifa', '白发', 'white_hair, '),
                ('youjiaofangdishang', '右脚放地上', 'right foot resting on the floor, '),
            ]
            for case in cases:
                select(engine, *case)
            assert query(engine, 'suijidansepimao')[0][0]['text'].endswith(' fur, ')
            for prefix in ('suij','suiji','suijin','suijinan','suijinv','suijinanxiang','suijinvxiang'):
                menu, _ = query(engine, prefix)
                assert menu[:2] == [{'text':'随机男性','comment':''},{'text':'随机女性','comment':''}]
            assert all(item['text'] not in {'随机男性','随机女性'} for item in query(engine, 'sui')[0])
            select(engine, 'suiji', '穗姬', 'suiji, ')
            portraits = {code: check_portraits(engine, code, person) for code, person in [
                ('suij', 'an adult man'), ('suijinan', 'an adult woman')]}
        finally:
            engine.close()

    def sha(name):
        return hashlib.sha256((ROOT / 'rime' / name).read_bytes()).hexdigest()

    report = dict(status='PASS', dictionary_sha256=sha('booru.tsv'),
                  native_dictionary_sha256=sha('booru.dict.yaml'), schema_sha256=sha('booru.schema.yaml'),
                  lua_sha256=sha('lua/booru_filter.lua'), selections=len(cases), portraits=portraits)
    (output / 'work-portraits.json').write_text(json.dumps(report, ensure_ascii=False, indent=2), encoding='utf-8')
    print(json.dumps(report, ensure_ascii=False))


if __name__ == '__main__':
    main()
