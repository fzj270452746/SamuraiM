//
//  SMJ_InscriptionSelectViewController.swift
//  Samurai Mahjong
//
//  Shown before each match: offers three random sword inscriptions on scroll
//  panels. Tapping one equips it and deals the hand (the coordinator handles
//  the transition into the game on `.chooseInscription`).
//

import UIKit

final class SMJ_InscriptionSelectViewController: UIViewController {

    private let store = SMJ_Store.shared
    private var offered: [SMJ_Inscription] = []
    private let background = SMJ_UkiyoBackgroundView()

    override var supportedInterfaceOrientations: UIInterfaceOrientationMask { .portrait }
    override var prefersStatusBarHidden: Bool { true }

    override func viewDidLoad() {
        super.viewDidLoad()
        view.backgroundColor = SMJ_AnimationFactory.cream

        background.frame = view.bounds
        background.autoresizingMask = [.flexibleWidth, .flexibleHeight]
        view.addSubview(background)

        // roll fresh offers using a time-independent seed (counter in coordinator
        // handles per-match seeding; here we just need three distinct ones).
        var rng = SMJ_SeededRNG(seed: UInt64(store.state.perf.sampleCount &+ 7) &* 2654435761)
        offered = SMJ_InscriptionEffects.offer(using: &rng)

        setupTitle()
        setupCards()
        setupBack()
    }

    private func setupTitle() {
        let title = UILabel()
        title.text = "Choose Your Blade"
        title.textColor = SMJ_AnimationFactory.ink
        title.font = UIFont(name: "HiraginoSans-W6", size: 30) ?? .systemFont(ofSize: 30, weight: .bold)
        title.textAlignment = .center
        title.translatesAutoresizingMaskIntoConstraints = false
        view.addSubview(title)
        NSLayoutConstraint.activate([
            title.centerXAnchor.constraint(equalTo: view.centerXAnchor),
            // Sit below the Back button (top-left) instead of sharing its row,
            // otherwise the centred title overlaps the "‹ Back" glyph.
            title.topAnchor.constraint(equalTo: view.safeAreaLayoutGuide.topAnchor, constant: 60)
        ])
    }

    private func setupCards() {
        let stack = UIStackView()
        stack.axis = .vertical
        stack.spacing = 18
        stack.distribution = .fillEqually
        stack.translatesAutoresizingMaskIntoConstraints = false
        view.addSubview(stack)

        for ins in offered {
            stack.addArrangedSubview(makeCard(ins))
        }

        NSLayoutConstraint.activate([
            stack.leadingAnchor.constraint(equalTo: view.leadingAnchor, constant: 24),
            stack.trailingAnchor.constraint(equalTo: view.trailingAnchor, constant: -24),
            stack.centerYAnchor.constraint(equalTo: view.centerYAnchor, constant: 10),
            stack.heightAnchor.constraint(equalTo: view.heightAnchor, multiplier: 0.62)
        ])
    }

    private func makeCard(_ ins: SMJ_Inscription) -> UIView {
        let panel = SMJ_ScrollPanel()
        panel.backgroundColor = .clear
        panel.isUserInteractionEnabled = true

        let kanji = UILabel()
        kanji.text = ins.kanji
        kanji.textColor = UIColor(smjHex: ins.accentHex)
        kanji.font = UIFont(name: "HiraginoMinchoProN-W6", size: 40) ?? .systemFont(ofSize: 40, weight: .black)
        kanji.translatesAutoresizingMaskIntoConstraints = false

        let name = UILabel()
        name.text = ins.displayName
        name.textColor = SMJ_AnimationFactory.ink
        name.font = .systemFont(ofSize: 22, weight: .bold)
        name.translatesAutoresizingMaskIntoConstraints = false

        let desc = UILabel()
        desc.text = ins.passiveDescription
        desc.textColor = SMJ_AnimationFactory.ink.withAlphaComponent(0.85)
        desc.font = .systemFont(ofSize: 15)
        desc.numberOfLines = 0
        desc.translatesAutoresizingMaskIntoConstraints = false

        panel.addSubview(kanji)
        panel.addSubview(name)
        panel.addSubview(desc)

        NSLayoutConstraint.activate([
            kanji.leadingAnchor.constraint(equalTo: panel.leadingAnchor, constant: 18),
            kanji.centerYAnchor.constraint(equalTo: panel.centerYAnchor),
            name.topAnchor.constraint(equalTo: panel.topAnchor, constant: 18),
            name.leadingAnchor.constraint(equalTo: kanji.trailingAnchor, constant: 18),
            desc.topAnchor.constraint(equalTo: name.bottomAnchor, constant: 8),
            desc.leadingAnchor.constraint(equalTo: kanji.trailingAnchor, constant: 18),
            desc.trailingAnchor.constraint(equalTo: panel.trailingAnchor, constant: -18)
        ])

        let tap = UITapGestureRecognizer(target: self, action: #selector(cardTapped(_:)))
        panel.addGestureRecognizer(tap)
        panel.tag = ins.rawValue
        return panel
    }

    @objc private func cardTapped(_ g: UITapGestureRecognizer) {
        guard let tag = g.view?.tag, let ins = SMJ_Inscription(rawValue: tag) else { return }
        SMJ_AnimationFactory.haptic(.medium, enabled: store.state.meta.hapticsEnabled)
        SMJ_AnimationFactory.playSwordSlash(in: view) { [weak self] in
            self?.store.dispatch(.chooseInscription(ins))
        }
    }

    private func setupBack() {
        let back = UIButton(type: .system)
        back.setTitle("‹ Back", for: .normal)
        back.setTitleColor(SMJ_AnimationFactory.ink, for: .normal)
        back.titleLabel?.font = .systemFont(ofSize: 18, weight: .semibold)
        back.translatesAutoresizingMaskIntoConstraints = false
        back.addAction(UIAction { [weak self] _ in self?.store.dispatch(.showHome) }, for: .touchUpInside)
        view.addSubview(back)
        NSLayoutConstraint.activate([
            back.leadingAnchor.constraint(equalTo: view.leadingAnchor, constant: 18),
            back.topAnchor.constraint(equalTo: view.safeAreaLayoutGuide.topAnchor, constant: 20)
        ])
    }
}
