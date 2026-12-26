#!/usr/bin/env python3
"""Writes data/ages.json: the Fourteen Ages, in which he comes as an animal. After the Vishnudharmottara Purana 1.176 to 189, which tells that in every
age an enemy with a boon was met by the one shape that the boon had forgotten; the enemies, the plots and the words here are our own.
One entry is at the same time a form (name, sash, power, kind, blow: like data/avatars.json and data/arms.json), an animal (beast: how it moves) and a
battle (foe, heart, theme). Lines that a voice may speak: ag_<n>_need and ag_<n>_after, assets/audio/voice/<id>.ogg."""
import json, os
OUT = os.path.join(os.path.dirname(os.path.abspath(__file__)), '..', 'data', 'ages.json')
A = []

# the light and the ground of each age; the keys are those of Scenery.EARTH
def ground(top, mid, low, sun, a, b, fog, far, near, amb='amb_wind', **k):
    return dict(top=top, mid=mid, low=low, sun=sun, a=a, b=b, fog=fog, far=far, near=near, amb=amb, **k)

# speed m/s; turn and grip: how quickly it turns and gathers speed; eye, back: height and distance of the camera; jump: speed upward; fall: part of gravity
def beast(speed, turn, grip, eye, back, jump=9.5, fall=1.0, bank=0.0):
    return dict(speed=speed, turn=turn, grip=grip, eye=eye, back=back, jump=jump, fall=fall, bank=bank)

def blow(name, meaning, text, color, hit, reach, wide, every, push=3.0, **k):
    return dict(name=name, meaning=meaning, text=text, act='cut', color=color, hit=hit, reach=reach, wide=wide, every=every, push=push, **k)

def age(id, name, meaning, animal, title, realm, sash, line, power, kind, every, body, own, foe, boon, heart, theme, telling, need, avesha, how, hint, after, stays, teaching, source):
    n = len(A) + 1
    A.append(dict(n=n, id=id, name=name, meaning=meaning, animal=animal, title=title, realm=realm, stage=0, index=100 + n, skin='#4a4fa3', cloth='#f4ead2', sash=sash, line=line,
        power=power, kind=kind, power_every=every, beast=body, blow=own, foe=foe, boon=boon, heart=heart, theme=theme, telling=telling, need=need, avesha=avesha, how=how, hint=hint,
        after=after, stays=stays, teaching=teaching, source=source))

FOREST = [["ea_tree", 40], ["ea_cliff", 7]]
age('nishapaksha', 'Nishapaksha', 'Wings of the Night', 'the owl', 'The Lamp That Held Its Breath', 'earth', '#8f86c8', 'Then I will come the way snow falls.',
    'The Stoop', 'dive', 9, beast(8.2, 7, 5, 2.0, 6.4, 7, .3, .5), blow('Talons', 'the blow out of silence', 'Only what he does not hear can touch him.', '#cfc6ff', 22, 3.0, 2.0, .6),
    dict(kind='ag_shade', name='Shabdabhuk, Who Eats Every Sound', tint='#6a6fd0', size=1.0), 'Nothing that can be heard can touch him',
    dict(name="The watchman's girl", models=[['mini', 0, 0, 0, .9]], she='she'),
    ground('#060a22', '#1b2550', '#46507e', '#9fb2ff', '#26382e', '#332f38', '#26305a', FOREST, [["ea_grass", 120], ["ea_flower", 20], ["ea_tree2", 6], ["ea_rock", 4]], 'amb_forest', stars=1, pitch=-34),
    ["In that age one came who had asked for a strange gift: nothing that can be heard shall ever harm me.",
     "Every sword sings a little, and every arrow hums. He heard them all, and smiled, and the forest fell silent behind him.",
     "Only the watchman's girl was still awake. She kept the last lamp, and hardly dared to breathe."],
    "“I must not cry,” she thought. “He would hear it. Can no one come without a sound?”",
    "The lamp rose in her hand, and the night stepped back.",
    ["Glide, and do not strike: silence gathers round you. One blow out of silence reaches him.", "Then he listens for you. Go away from him, and be quiet again."],
    "Do not attack, dodge or jump for a moment. When the silence is full, strike once.",
    "Since that night no one hears an owl fly. Children who lie awake know: something kind is awake as well.",
    "The girl grew old, and never told anyone what she had seen. She only left the window open.",
    "The ear does not hear it. It is that by which the ear hears.", 'after the Kena Upanishad, first part')

age('meghadanta', 'Meghadanta', 'the Cloud-Tusked', 'the elephant', 'The Man Who Was in the Way', 'earth', '#9aa8c8', 'Then let there be no weapon, and no hand.',
    'The Great Charge', 'charge', 7, beast(6.0, 3.2, 3.2, 2.9, 8.6, 6), blow('Tusks', 'the weight of a cloud', 'Near a boulder or a dead tree: take it up, then throw it.', '#dfe8ff', 26, 4.4, 2.2, .9, 7),
    dict(kind='ag_titan', name='Astrajit, Who Has Conquered Every Weapon', tint='#c06a3a', size=1.1), 'No hand that holds a weapon can harm him',
    dict(name='The old farmer', models=[['hariya', 0, 0, 0, 1]], she='he'),
    ground('#4d5c92', '#c79a78', '#ffd08a', '#ffc98a', '#7d7436', '#9a8240', '#d8b488', [["ea_hut", 5], ["ea_tree", 14]], [["ea_crop", 90], ["ea_grass", 40]], 'amb_fields', pitch=-28),
    ["He had looked long at everything that can wound. Then he asked: no hand that holds a weapon shall ever kill me.",
     "The bravest went out with their spears, and came home without them. After that nobody went out at all.",
     "He came to tread down the young rice. An old farmer stood in front of it. He had never owned anything but a hoe, and he had lent it to someone."],
    "“I have no weapon,” the old man said. “I am only in the way. I shall go on being in the way.”",
    "The old man lifted his empty hand, and it was enough.",
    ["Go to a boulder and strike: the trunk takes it up. Strike again and it flies.", "When he reels, charge."],
    "Boulders and dead trees lie about. Take one up with a blow, and throw it at him.",
    "An elephant still tries the ground before each step. Whoever is so strong must know what is under his foot.",
    "In that country they leave the last row of the rice standing. It is for the one who was in the way.",
    "This self in my heart is smaller than a grain of rice, and greater than the earth, and greater than the sky.", 'after the Chandogya Upanishad 3.14.3')

age('sagarapaksha', 'Sagarapaksha', "the Sea's Wing", 'the great ray', 'The Fire on the Beach', 'earth', '#3f9fc0', 'There is a little room between the two. I have always liked it there.',
    'The Lift', 'wave', 5, beast(8.8, 5, 4, 1.9, 7.2, 8, .35, .6), blow('Wings', 'the edge of the wave', 'While he hangs in the air, strike.', '#9fe8ff', 20, 3.6, 2.8, .5),
    dict(kind='ag_digger', name='Tatachara, Who Walks the Edge', tint='#3a9a8a', size=1.0), 'Neither on the earth nor in the water can he be killed',
    dict(name='The fisherman', models=[['dara', 0, 0, 0, 1]], she='he'),
    ground('#2a3f7c', '#c78f8f', '#ffcf98', '#ffd9a8', '#b89a66', '#8f7650', '#c8b0a8', [["ea_tree2", 14], ["ea_rock", 10]], [["ea_grass", 24], ["ea_rock", 5]], 'amb_shore', sea=True, pitch=-22),
    ["“Not on the earth,” he had asked, “and not in the water.” He thought that this was everything there is.",
     "He lived on the strip where the wave runs out, and broke the boats when they came home.",
     "A fisherman had kept a fire on the beach for three nights. His brothers were still out there. The driftwood was gone."],
    "“If it goes out, they have no shore,” he said, and he put his own oar into the flames.",
    "The fire stood up as high as a mast, and the oar did not burn.",
    ["Sweep under him with your power, and he is lifted: neither earth nor water.", "Strike while he hangs."],
    "Use your power when he is in front of you. It carries you under him.",
    "Rays still leap out of the sea, and no one knows why. The fishermen say: he looks if someone is in between.",
    "All the brothers came home. They made him a new oar, and each of them carved a wave on it.",
    "As a great fish goes along both banks of a river, the near and the far, so the one within goes between waking and dream.", 'after the Brihadaranyaka Upanishad 4.3.18')

age('ghatapala', 'Ghatapala', 'Keeper of the Ford', 'the gharial', 'The Log by the River', 'earth', '#7fa05a', 'I shall lie here for a while. He looks tired. He will want to sit down.',
    'The Tail', 'slam', 8, beast(5.6, 3.4, 4, 1.5, 7.4, 5), blow('Jaws', 'a very long patience', 'Lie still at the edge of the water. When he comes, bite, and drag him in.', '#d8f0a0', 20, 4.2, 1.6, .8, 2),
    dict(kind='ag_digger', name='Trishnaka, the Thirst at the Ford', tint='#c08a2a', size=1.0), 'Only deep water can end him, and he will not go near it',
    dict(name='The old cow', models=[['vn_cow', 0, 0, 0, 1], ['vn_cow', 1.5, 0, .9, .5]], she='she'),
    ground('#3f6a86', '#a8b890', '#f0d8a0', '#ffe8b8', '#6e6a3c', '#8a7648', '#b8bc98', [["ea_tree", 26], ["ea_tree2", 12]], [["ea_grass", 130], ["nd_reed", 14], ["ea_rock", 3]], 'amb_forest', pitch=-40),
    ["He knew the one thing that could end him: deep water. So he never went near it, and let nobody else go near it either.",
     "The herds stood on the bank and thirsted, with the river in front of them.",
     "One old cow walked on. She was too old to be afraid, and there was a calf behind her."],
    "She went one step, and rested, and went one step. The calf put its feet where hers had been.",
    "She lowered her head, and the ground shook under it as if a mountain had bowed.",
    ["Lie still at the edge of the pool. He takes you for a log, and comes.", "Then bite, and pull him into the deep."],
    "Go to the pool and do not move. Wait until he stands beside you.",
    "The gharial still lies at the ford with his long mouth open, as if he smiled. The cows drink beside him.",
    "The calf has had calves. All of them go to the water without looking round.",
    "Sitting still, he goes far. Lying down, he goes everywhere.", 'after the Katha Upanishad 1.2.21')

age('himahamsa', 'Himahamsa', 'Who Crosses the Summits', 'the bar-headed goose', 'The Blanket', 'earth', '#a8c8e8', 'Above the sky? I was going there anyway. Come.',
    'Wing Gale', 'tornado', 8, beast(8.6, 7, 5, 2.2, 7.0, 7, .3, .5), blow('Wings', 'the beat that does not tire', 'Beat him until he reels, then take hold of him.', '#e8f6ff', 18, 3.6, 2.4, .5, 5),
    dict(kind='ag_shade', name='Taladhipa, Lord of Everything Below', tint='#5a7ac0', size=.95), 'He can die only above the sky',
    dict(name='The girl with the blanket', models=[['chhoti', 0, 0, 0, .75]], she='she'),
    ground('#0b1238', '#3a4a86', '#a07a9a', '#c0ccff', '#b4bcd2', '#868ea8', '#5a689a', [["ea_cliff", 18]], [["ea_rock", 6]], 'amb_wind', stars=.7, pitch=-26),
    ["“Above the sky or nowhere,” he had answered, when he was asked where he would like to die. He knew that no one can go there.",
     "He laid his shadow on the high passes. Whoever was on the way stayed on the way.",
     "A small girl was carrying a blanket over the mountain to her grandmother. The snow was up to her knees."],
    "“It is not far,” she told the blanket. She had been telling it that since yesterday.",
    "The snow stood still in the air around her, every flake of it.",
    ["Beat him with your wings until he reels, then strike once more to take hold of him.", "Fly through the rings of light. They lead up, round and round, above the sky."],
    "When he reels, go close and strike: you take hold of him. Then follow the rings.",
    "Each autumn the geese cross the highest mountains by night, and call, so that no one is left behind.",
    "The blanket arrived. It was cold on one side, and on the other there was a feather.",
    "There is one swan in the middle of this world. He is the fire that has gone into the water. Who knows him goes beyond death.", 'after the Shvetashvatara Upanishad 6.15')

age('shashikesara', 'Shashikesara', 'the Moon-Maned', 'the white horse', 'From Door to Door', 'svarga', '#e8e0ff', 'He need not die. He only need not arrive.',
    'The Long Leap', 'dash', 6, beast(9.5, 4.2, 4, 2.5, 7.6, 10), blow('Hooves', 'the wind has feet', 'Run round and round, past the lamps, faster and faster.', '#f4f0ff', 24, 3.4, 2.4, .6, 9),
    dict(kind='ag_titan', name='Nityajiva, Who Cannot End', tint='#8a5ac0', size=.9), 'He cannot die',
    dict(name='The child of the devas', models=[['kshana', 0, 0, 0, .8]], she='the child'),
    ground('#1a2264', '#6a74c8', '#e8b8e0', '#ffe4f0', '#9aa3c4', '#8a7fc0', '#a8a8dc', [["sv_cloud", 26], ["sv_tower", 5]], [["sv_cloud", 5]], 'amb_wind', stars=.6, pitch=-36),
    ["He could not die. It had been given to him, and he had never asked what it was for.",
     "He was on his way to the last bright city of the devas. He had time. He had nothing else.",
     "A child ran ahead of him from door to door and knocked, until there was no breath left."],
    "“He is coming,” the child said at the last door. “I don't know what to do. I only know how to run.”",
    "The child stood up, and for a moment the wind waited to be told where to go.",
    ["Let him climb upon you, and run: from lamp to lamp, round and round, faster and faster.", "When the wind sings, throw him off."],
    "Run in a great circle, past one lamp after the other. Do not stop between them.",
    "Sometimes a horse lifts its head at nothing. It hears him pass in the wind, still going round the world.",
    "The child is grown now, and a messenger. Nobody has ever arrived so quickly with good news.",
    "The dawn is the head of the horse, the sun is its eye, the wind is its breath.", 'after the Brihadaranyaka Upanishad 1.1.1')

age('vajrashalka', 'Vajrashalka', 'the Diamond-Scaled', 'the pangolin', 'Seven Grains', 'earth', '#c89a5a', 'Good. I have always wanted to see what is under things.',
    'The Ball', 'charge', 6, beast(6.6, 7, 7, 1.6, 6.2, 7), blow('Claws', 'they open what is closed', 'Dig where the ground moves.', '#ffdc9a', 18, 2.8, 1.8, .5),
    dict(kind='ag_digger', name='Bijachora, the Thief of Seed', tint='#8a7a3a', size=.95), 'Nothing that walks on the earth can touch him',
    dict(name='The old woman with the seed', models=[['amma', 0, 0, 0, 1]], she='she'),
    ground('#56608c', '#b89a80', '#e8c090', '#ffdcae', '#8a6844', '#6e5236', '#c0a488', [["ea_hut", 6], ["ea_deadtree", 16]], [["ea_deadtree", 3], ["ea_rock", 4], ["ea_grass", 16]], 'amb_wind', pitch=-44),
    ["“Nothing that walks on the earth shall touch me,” he had asked, and then he went under it.",
     "He took all the seed with him, every grain, and lay down upon it in the dark. That spring nothing came up.",
     "An old woman had seven grains left, tied into the corner of her shawl. She was hungry, and did not eat them."],
    "“These are not mine,” she told her stomach. “These are the field. It is only asleep.”",
    "She set her foot on the ground, and far below somebody was afraid of it.",
    ["Follow the moving ground. Dig there with a blow, or roll over it with your power.", "When he is thrown out, strike, before he is under again."],
    "The heap of earth that moves is he. Get close to it and strike.",
    "The pangolin digs by night, and rain finds the roots there. When it is afraid it rolls up, and is a seed.",
    "She planted the seven grains. It was a small field, and everyone in the world has eaten from it since.",
    "“Break the seed. What do you see?” “Nothing at all.” “From that, which you do not see, this great tree stands.”", 'after the Chandogya Upanishad 6.12')

age('himadvipin', 'Himadvipin', 'Ghost of the Snows', 'the snow leopard', 'The Kid Inside the Coat', 'earth', '#c8d4e4', 'There is always something higher. It is usually quiet.',
    'Ghost of the Snow', 'dive', 11, beast(8.2, 10, 9, 1.7, 6.6, 11.5), blow('The Leap', 'out of the sky', 'From a high rock, leap upon him.', '#eef6ff', 20, 3.0, 2.0, .5, 3, claws=1),
    dict(kind='ag_digger', name='Shikharin, Who Sits on the Summit', tint='#7a8ab0', size=1.0), 'No one who comes from below can overcome him',
    dict(name='The goat boy', models=[['bir', 0, 0, 0, .85]], she='he'),
    ground('#30406e', '#8f9cc0', '#f0d0c0', '#ffe8dc', '#c4cad8', '#98a0b4', '#a8b2cc', [["ea_cliff", 16], ["pk_pine", 14]], [["ea_rock", 6]], 'amb_wind', pitch=-30),
    ["He had asked that no one who comes from below should ever overcome him. Then he climbed to the highest place there is, and sat down.",
     "From there he rolled stones at everything that lived. The goats went, and the pines, and at last the bells.",
     "A boy had one kid left, and carried it inside his coat. It was very heavy for such a small goat."],
    "“We go up,” he told it. “I know that he is there. But the grass is there too, and you are hungry.”",
    "The boy looked up, and he who sat above everyone looked, for one breath, up at him.",
    ["Jump onto one of the high rocks. Wait until he comes near.", "Then strike: you fall upon him out of the sky. From below nothing reaches him."],
    "Go to a high rock and press jump. From the top, strike when he is close.",
    "Hardly anyone ever sees a snow leopard. Those who did speak of it softly, and only to one person.",
    "The kid ate for three days. Then the bells came back, one after the other.",
    "He is hidden in all beings, and does not show himself. They see him whose sight has become fine and still.", 'after the Katha Upanishad 1.3.12')

age('urnanabha', 'Urnanabha', 'Who Spins the World', 'the golden spider', 'When Something Breaks', 'svarga', '#ffcf6a', 'Then no blow at all. Hold still, this will not hurt.',
    'The World-Web', 'roots', 10, beast(8.0, 9, 9, 1.8, 6.8, 9), blow('Thread', 'what holds everything', 'Walk all the way round him. Then tie the thread to a pillar.', '#ffe49a', 14, 3.4, 2.4, .5, 1, hold=1.2),
    dict(kind='ag_digger', name='Bhedaka, Who Takes Everything Apart', tint='#a04a6a', size=1.0), 'No blow can harm him',
    dict(name='The weaver', models=[['lata', 0, 0, 0, 1]], she='she'),
    ground('#3a4a9a', '#a088c8', '#f4ccb0', '#fff0dc', '#a29a90', '#a5854a', '#d8c8e4', [["sv_cloud", 16], ["sv_tower", 5]], [["sv_tree", 7], ["ea_flower", 40]], 'amb_wind', pitch=-38),
    ["“No blow shall end me,” he had asked, and no blow did. They sank into him as into wool.",
     "Whatever he touched came apart: the cloth, the nests, the bridges, and people who had been friends.",
     "A weaver sat at her loom in the torn garden. The thread broke, and she tied it, and it broke, and she tied it."],
    "“I know only this one thing,” she said. “When something breaks, you tie it.”",
    "She drew one thread between her hands, and all of heaven hung from it.",
    ["Walk all the way round him: each round is a thread.", "Then go to a pillar and strike, to tie it. Four threads will hold him."],
    "Keep near him and go round him once. Then strike beside a pillar.",
    "After a damp night the webs are full of light. The weavers bid them good morning before they begin.",
    "They mended the garden with her cloth. In the evening one can still see the seams, and they are the best of it.",
    "As a spider sends out its thread and draws it in again, so everything here comes out of the Imperishable.", 'after the Mundaka Upanishad 1.1.7')

age('chatushpada', 'Chatushpada', 'Who Stands on Four Feet', 'the white bull', 'A Hundred Days at the Gate', 'svarga', '#f0e2c0', 'Go on. I am listening. I have four feet, and I am standing on all of them.',
    'Four Feet', 'shield', 11, beast(5.8, 4, 5, 2.4, 7.8, 5), blow('Horns', 'only for the small ones', 'Do not strike him. Stand still, look at him, and bear it.', '#fff0c8', 24, 3.6, 2.0, .8, 8),
    dict(kind='ag_titan', name='Krodhabhuk, Who Feeds on Anger', tint='#d03a2a', size=1.2), 'No one who is angry can kill him',
    dict(name='The gatekeeper', models=[['dvara', 0, 0, 0, 1]], she='he'),
    ground('#35469a', '#c89aa0', '#ffc890', '#ffe0b8', '#b0a8b0', '#a5854a', '#dcc0c0', [["sv_cloud", 16], ["sv_tower", 7]], [["sv_arch", 4], ["sv_pillar", 6]], 'amb_wind', pitch=-26),
    ["“No one who is angry shall kill me,” he had asked, and he knew how to make everybody angry.",
     "They came against him shouting, and he grew. They hated him, and he grew. He stood as high as the gates.",
     "The gatekeeper had been insulted for a hundred days. He went on holding the gate open, for that was what he was there for."],
    "“You may be right about me,” he said on the last evening. “But people are still on their way home.”",
    "The gatekeeper smiled at him. That was the first thing that ever hurt him.",
    ["Do not strike him. Stand still when he strikes, and bear it: each blow you bear makes him smaller.", "Your power plants all four feet: then nothing moves you."],
    "Stand still and let him strike you. If you strike him, he grows.",
    "A bull stands in the middle of the road, and the world goes round him. He is not stubborn. He is practising.",
    "The gate is still open. Nobody remembers any more that it could be closed.",
    "Whose heart is not shaken in sorrow, from whom longing, fear and anger have gone: he is called still.", 'after the Bhagavad Gita 2.56')

age('chandrariksha', 'Chandrariksha', 'Moon on Her Breast', 'the she-bear', 'The Two Who Did Not Look', 'earth', '#6a5a8c', 'Has no one told him about mothers?',
    "The Mother's Roar", 'slam', 10, beast(7.0, 6, 6, 2.0, 7.0, 7), blow('Paws', 'they can also be gentle', 'When he lifts his arm against the children, answer him.', '#e8d8ff', 24, 3.6, 2.4, .7, 7),
    dict(kind='ag_digger', name='Baladrohin, the Enemy of the Small', tint='#9a3a4a', size=1.05), 'No god, no man and no beast that is male can kill him',
    dict(name='The two children', models=[['kanu', -.4, 0, .1, .78], ['mini', .4, 0, 0, .6]], she='he'),
    ground('#1c2450', '#5a5a90', '#d09aa0', '#d8d0ff', '#3e5238', '#54482f', '#5c608c', FOREST, [["ea_grass", 130], ["ea_flower", 30], ["ea_tree2", 5], ["ea_rock", 5]], 'amb_forest', stars=.6, pitch=-32),
    ["“No god, no man, no beast that is male,” he had asked. It did not occur to him that there was anyone else.",
     "He hunted the small ones, because they cannot run far.",
     "A boy had his sister by the hand. They had no mother any more, and he had said that he would do it."],
    "“Don't look,” he told her, and stood in front of her. He came up to the monster's knee.",
    "The boy spread his arms, and there was a whole forest behind him.",
    ["He wants the children. Stay between him and them.", "When he lifts his arm against them, strike: that is the blow he cannot bear."],
    "Stand near the children. Strike in the moment when he lifts his arm.",
    "The bear wears the new moon on her breast. Lost children say the night was dark, and warm, and breathed.",
    "He still says that he did it alone. His sister lets him say it.",
    "You are woman, you are man, you are the boy and the girl. You are the old one who goes leaning on a staff.", 'after the Shvetashvatara Upanishad 4.3')

age('madhusangha', 'Madhusangha', 'the Ten Thousand', 'the swarm of bees', 'The Last Flower', 'earth', '#ffb83a', 'Neither one nor two. We shall be there directly.',
    'One Hum', 'orbs', 10, beast(10.0, 12, 8, 1.7, 5.0, 7, .3), blow('Darts', 'ten thousand small ones', 'Fly through his men: whoever you touch is free.', '#ffd86a', 14, 3.2, 3.0, .35, 1),
    dict(kind='ag_shade', name='Ekakin, Who Is Alone', tint='#8a8a9a', size=1.05), 'Neither he nor she, neither one nor two can harm him',
    dict(name='The old gardener', models=[['devan', 0, 0, 0, 1]], she='he'),
    ground('#34406e', '#7c84a8', '#d8b088', '#ffe0b0', '#464e42', '#5a5042', '#9494a4', [["ea_tree", 22], ["ea_hut", 4]], [["ea_flower", 60], ["ea_grass", 60], ["ea_tree2", 5]], 'amb_fields', pitch=-46),
    ["“Neither a he nor a she,” he had asked, “neither one nor two.” He had counted everything, and felt safe.",
     "He put out the gardens, for he could not bear it when things belong together. His men walked in rows, and each of them was alone.",
     "An old gardener went to the last flower every morning and talked to it, so that it should not think it was the last."],
    "“Somebody will come,” he told it. “Somebody always comes. You only have to stay open.”",
    "The old man opened his hand, and there was a whole summer in it.",
    ["Fly through his men. Each one you touch remembers that he belongs somewhere.", "Wake the three sleeping flowers. Then cover him, and stay."],
    "Fly right into them. When none are left, wake the three flowers. Then stay on him, and give way when he gathers his smoke.",
    "This is why bees hum. Each one says a small part of a word, and only all of them together can say it.",
    "There are so many flowers in that garden now that he cannot talk to all of them. He tries.",
    "This earth is honey for all beings, and all beings are honey for this earth.", 'after the Brihadaranyaka Upanishad 2.5.1')

age('nilakalapa', 'Nilakalapa', 'the Blue-Throated Fan', 'the peacock', 'What Became of the Poison', 'earth', '#2f8fd8', 'Give it to me. All of it. I know what can be made of that.',
    'The Fan', 'nova', .5, beast(7.4, 9, 9, 1.9, 7.4, 8, .6), blow('The Dancing Step', 'beak, spur and wing', 'Open the fan in the stream of poison, and drink it.', '#7ff0e0', 22, 3.2, 2.6, .5, 4),
    dict(kind='ag_serpent', name='Vishamegha, the Cloud of Poison', tint='#8adf3a', size=1.0), 'No one can bear to look at him, neither god nor man',
    dict(name='The girl who waits for rain', models=[['chhoti', 0, 0, 0, .75]], she='she'),
    ground('#2a2440', '#6a6a4a', '#b8b060', '#e8e0a0', '#7a6f4c', '#8f7a52', '#8a8860', [["ea_deadtree", 22], ["ea_cliff", 9]], [["ea_grass", 70], ["ea_deadtree", 3], ["ea_rock", 4]], 'amb_wind', pitch=-34),
    ["He was made of all that was ever swallowed and never said. He had asked that no one, god or man, should be able to bear the sight of him.",
     "He lay down round the last lake and breathed. The rain stayed away. The leaves went grey, and one colour after the other left the world.",
     "A small girl still climbed the hill each morning, to see if it would rain. She had painted a cloud on her hand, so that the sky would remember."],
    "“It is only late,” she said, and held up her hand. “It is a big sky. It has a long way to come.”",
    "She opened her eyes and looked at him, and it was he who had to look away.",
    ["When he breathes poison, open your fan and stand in the stream. Each stream becomes a colour.", "When the fan is full of colour, dance."],
    "Open the fan with your power, and stand between him and the child.",
    "When the first rain comes, the peacock opens his fan and dances. He shows the sky what became of the poison.",
    "The girl washed her hands in the rain, and the cloud came off. She did not mind. She had the real one.",
    "You are the dark blue bird, and the green one with red eyes. You are the cloud with the lightning in it, the seasons and the seas.", 'after the Shvetashvatara Upanishad 4.4')

age('anugamin', 'Anugamin', 'Who Goes with You', 'the dog', 'Somebody on the Road', 'earth', '#b88a5a', 'I will not look for him, then. I will smell how sad he is.',
    'He Lies Down', 'hold', 1.5, beast(7.6, 10, 9, 1.4, 5.4, 8), blow('A Bark', 'it means: I am here', 'Barking drives away false things, and frightens true ones.', '#ffdca0', 12, 3.4, 2.6, .6, 4),
    dict(kind='ag_shade', name='Timiraksha, the Eye of Darkness', tint='#5a4a7a', size=1.0), 'Nothing seen here is true, and whoever hates him feeds him',
    dict(name='The old woman on the road', models=[['sumati', 0, 0, 0, 1]], she='she'),
    ground('#0a0a1c', '#1e1a38', '#3a2c50', '#8a80b8', '#3a3440', '#4a3e3c', '#1a1630', [["ea_deadtree", 24], ["ea_cliff", 6]], [["ea_grass", 60], ["ea_deadtree", 4], ["ea_rock", 4]], 'amb_wind', stars=.3, pitch=-30),
    ["He had asked that nothing which is seen in his darkness should be true, and that whoever hates him should make him stronger.",
     "So friends struck at friends, and heroes fought with their own shadows, and he grew fat on it.",
     "An old woman was walking home through that dark. She had been walking for a year, and nobody had gone with her."],
    "“I cannot see the way,” she said into the dark. “But if someone is there, we could go together.”",
    "She held out her hand to the dark, and the dark did not know what to do with it.",
    ["Do not trust what you see. Low lights near the ground are his scent. Follow them.", "When you find him, do not strike. Lie down beside him."],
    "Look for the small lights close to the ground, and go where they go.",
    "A dog does not ask who you are, or what you have done. He gets up, and goes with you.",
    "They came home together, the old woman, the dog, and one small shadow who did not want to be alone.",
    "Whoever sees all beings in himself, and himself in all beings, turns away from no one.", 'after the Isha Upanishad 6')

VIBHUTI = ["The storyteller of this game believes this, and tells it to you as it was told to him.",
    "The one light is in everyone, but it does not shine equally in all things. Wherever something is glorious, says the Lord of the Gita, know that it has sprung from a spark of my splendour (10.41).",
    "A king who is just while nobody watches, a sage whose word stays true for a thousand years, a mother who goes back into the burning house: these are his splendours. They are called vibhuti.",
    "And sometimes, for one breath and for one need, he enters a being, and it does what it could never have done. This is called avesha.",
    "Then he is gone again. The girl with the lamp is a girl with a lamp, and rather tired, and entirely herself.",
    "And sometimes he comes himself. Then he takes whatever body the need has, with fins or with wings or with four feet and a tail. He made them all, and all of them are his, and none of them is too small.",
    "So be polite to animals. One never knows."]

# what people in the kingdoms say when he walks past as an animal
SEEN = {
    'nishapaksha': ["An owl, and by day! Shh. Let it think that we think it is asleep.", "It looked at me as if it knew what I was going to say. So I did not say it."],
    'meghadanta': ["Make room, make room! No, he is making room for us.", "My grandmother says that rain follows him. Bring in the washing. No, leave it."],
    'sagarapaksha': ["It flies! Over the road! With no water at all!", "Look at its shadow. It is like having a very polite cloud."],
    'ghatapala': ["Don't be afraid of him. He is smiling. I think that he is smiling.", "He waited for the ducks to cross. I saw it."],
    'himahamsa': ["A goose from over the mountains! Ask her if it is cold up there.", "She walked with me as far as the corner. I feel taller."],
    'shashikesara': ["Did you hear hooves? I heard bells.", "He put his nose in my hand, and there was nothing in it, and he did not mind."],
    'vajrashalka': ["It has a coat like a pine cone. May I knock on it? I shall not knock on it.", "It is so shy, and it came all the same."],
    'himadvipin': ["Snow, with eyes in it.", "He yawned. I have never been so honoured."],
    'urnanabha': ["Do not sweep there today. She is passing.", "I asked her how she does it. She showed me. I am going to need a longer lifetime."],
    'chatushpada': ["Touch his shoulder, quickly, it is lucky. Oh. He stopped for it.", "The whole street is walking slower. It is rather nice."],
    'chandrariksha': ["Mother, there is a bear, and she has a moon on.", "The children are asleep in her shadow. All of them. At noon!"],
    'madhusangha': ["Listen! They are humming something. I know it. What is it?", "They sat on my hat for a while. I have decided to keep the hat on."],
    'nilakalapa': ["Look! Look! Oh, please, open it. Only once.", "It will rain. My feet want to dance already."],
    'anugamin': ["Whose dog is that? Nobody's? Then he is everybody's.", "He walked me home yesterday. I had not told him where I live."]}
for a in A:
    a['seen'] = SEEN[a['id']]
    for k in ('need', 'after'):
        assert len(a[k]) < 120, (a['id'], k, len(a[k]))
n = sum(len(a['need']) + len(a['after']) for a in A)
assert n < 3200, n
json.dump(dict(ages=A, vibhuti=VIBHUTI), open(OUT, 'w'), ensure_ascii=False, indent=1)
print(len(A), 'ages,', n, 'letters to speak')

# the spoken lines go into the casting sheet of the voices: she tells the ages, and he speaks for the men in need
import os
CAST = os.path.join(os.path.dirname(os.path.abspath(__file__)), 'voice_cast.json')
V = json.load(open(CAST))
V['lines'] = {k: v for k, v in V['lines'].items() if not k.startswith('ag_')}
for a in A:
    V['lines']['ag_%d_need' % a['n']] = {'speaker': 'narrator' if a['n'] in (2, 3, 10, 12) else 'narrator_b', 'text': a['need']}
    V['lines']['ag_%d_after' % a['n']] = {'speaker': 'narrator_b', 'text': a['after']}
json.dump(V, open(CAST, 'w'), indent=1, ensure_ascii=False)
