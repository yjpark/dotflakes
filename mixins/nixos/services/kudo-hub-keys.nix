{ pkgs, ... }: {
  services.hub.trustFile = pkgs.writeText "kudo-hub-trust" ''
    hub 4bcecd34ca3fe63626a026c9e44e7f9f76de962e11cd323f367b08236778419e peer,node,consumer
    edger cad2c628cf11b0d3536efb564eb92ba71c21b40dd07ba3fe029c2e57672af751 peer,node,session,consumer
    pc e58d9dcba52cc1d0414e8a7cbeba0e00a1051a000d0d5cdb723ee31bd3eb75b6 peer,node,session,consumer
    yolo 7e517cb31f88c4327836851b632803cc6f2d399bfdb570c4d1c2c1272d5d8430 node,session,consumer
    yolo 98eedc61c48832ce962939d6c8fbb9f3c175b6dcf47198a69c6785ad9af3edee node,session,consumer
    office-personal 5b2d88578e5ffec973c4137681010fbd5f4320b086c968661bc5c0b5a876730f session,consumer
    mbp 3e63b530c43bc8f305983022e470215e55fe5025446e56a73ff2a941d05311ae node,session,consumer
    sora 01c943a4802e07940630df7edbc8d7a6ae34841442c3bd5ef5e98e7f13548cc4 node,session,consumer
    p2 5143154b12ace4a46e803b219cdbae6ee5ba9ab6e9d3486c571ca60365b195d0 node,consumer
    a13 55b915363e6351f0f244c7bc86c5838f5e06d3eb1f78de473895f8f30ef282d9 node,consumer
    g1 198daf801b6a1f95a54c327bf3124fc48e1202766f761583045c786a2910917e node,consumer
  '';
}
