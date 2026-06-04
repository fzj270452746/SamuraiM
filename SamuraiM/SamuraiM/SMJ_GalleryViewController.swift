//
//  SMJ_GalleryViewController.swift
//  Samurai Mahjong
//
//  The "Sword Inscription Museum" — a scrollable list of all inscriptions,
//  showing which the player has unlocked and what each passive does. Purely
//  presentational (no gameplay impact).
//

import UIKit

final class SMJ_GalleryViewController: UIViewController {

    private let store = SMJ_Store.shared
    private let background = SMJ_UkiyoBackgroundView()

    override var supportedInterfaceOrientations: UIInterfaceOrientationMask { .portrait }
    override var prefersStatusBarHidden: Bool { true }

    override func viewDidLoad() {
        super.viewDidLoad()
        view.backgroundColor = SMJ_AnimationFactory.cream

        background.frame = view.bounds
        background.autoresizingMask = [.flexibleWidth, .flexibleHeight]
        view.addSubview(background)

        let title = UILabel()
        title.text = "Blade Gallery"
        title.textColor = SMJ_AnimationFactory.ink
        title.font = UIFont(name: "HiraginoSans-W6", size: 30) ?? .systemFont(ofSize: 30, weight: .bold)
        title.textAlignment = .center
        title.translatesAutoresizingMaskIntoConstraints = false
        view.addSubview(title)

        let back = UIButton(type: .system)
        back.setTitle("‹ Back", for: .normal)
        back.setTitleColor(SMJ_AnimationFactory.ink, for: .normal)
        back.titleLabel?.font = .systemFont(ofSize: 18, weight: .semibold)
        back.translatesAutoresizingMaskIntoConstraints = false
        back.addAction(UIAction { [weak self] _ in self?.store.dispatch(.showHome) }, for: .touchUpInside)
        view.addSubview(back)

        let scroll = UIScrollView()
        scroll.translatesAutoresizingMaskIntoConstraints = false
        view.addSubview(scroll)

        let stack = UIStackView()
        stack.axis = .vertical
        stack.spacing = 16
        stack.translatesAutoresizingMaskIntoConstraints = false
        scroll.addSubview(stack)

        let unlocked = store.state.meta.unlockedInscriptions
        for ins in SMJ_Inscription.allCases {
            stack.addArrangedSubview(makeRow(ins, unlocked: unlocked.contains(ins.rawValue)))
        }

        NSLayoutConstraint.activate([
            back.leadingAnchor.constraint(equalTo: view.leadingAnchor, constant: 18),
            back.topAnchor.constraint(equalTo: view.safeAreaLayoutGuide.topAnchor, constant: 20),
            title.centerXAnchor.constraint(equalTo: view.centerXAnchor),
            title.topAnchor.constraint(equalTo: view.safeAreaLayoutGuide.topAnchor, constant: 18),
            scroll.topAnchor.constraint(equalTo: title.bottomAnchor, constant: 20),
            scroll.leadingAnchor.constraint(equalTo: view.leadingAnchor, constant: 20),
            scroll.trailingAnchor.constraint(equalTo: view.trailingAnchor, constant: -20),
            scroll.bottomAnchor.constraint(equalTo: view.safeAreaLayoutGuide.bottomAnchor, constant: -20),
            stack.topAnchor.constraint(equalTo: scroll.topAnchor),
            stack.leadingAnchor.constraint(equalTo: scroll.leadingAnchor),
            stack.trailingAnchor.constraint(equalTo: scroll.trailingAnchor),
            stack.bottomAnchor.constraint(equalTo: scroll.bottomAnchor),
            stack.widthAnchor.constraint(equalTo: scroll.widthAnchor)
        ])
    }

    private func makeRow(_ ins: SMJ_Inscription, unlocked: Bool) -> UIView {
        let panel = SMJ_ScrollPanel()
        panel.backgroundColor = .clear
        panel.heightAnchor.constraint(equalToConstant: 120).isActive = true

        let kanji = UILabel()
        kanji.text = unlocked ? ins.kanji : "??"
        kanji.textColor = unlocked ? UIColor(smjHex: ins.accentHex) : .gray
        kanji.font = UIFont(name: "HiraginoMinchoProN-W6", size: 38) ?? .systemFont(ofSize: 38, weight: .black)
        kanji.translatesAutoresizingMaskIntoConstraints = false

        let name = UILabel()
        name.text = unlocked ? ins.displayName : "Locked"
        name.textColor = SMJ_AnimationFactory.ink
        name.font = .systemFont(ofSize: 20, weight: .bold)
        name.translatesAutoresizingMaskIntoConstraints = false

        let desc = UILabel()
        desc.text = unlocked ? ins.passiveDescription : "Equip and play to unlock."
        desc.textColor = SMJ_AnimationFactory.ink.withAlphaComponent(0.8)
        desc.font = .systemFont(ofSize: 14)
        desc.numberOfLines = 0
        desc.translatesAutoresizingMaskIntoConstraints = false

        panel.addSubview(kanji); panel.addSubview(name); panel.addSubview(desc)
        NSLayoutConstraint.activate([
            kanji.leadingAnchor.constraint(equalTo: panel.leadingAnchor, constant: 16),
            kanji.centerYAnchor.constraint(equalTo: panel.centerYAnchor),
            name.topAnchor.constraint(equalTo: panel.topAnchor, constant: 16),
            name.leadingAnchor.constraint(equalTo: kanji.trailingAnchor, constant: 16),
            desc.topAnchor.constraint(equalTo: name.bottomAnchor, constant: 6),
            desc.leadingAnchor.constraint(equalTo: kanji.trailingAnchor, constant: 16),
            desc.trailingAnchor.constraint(equalTo: panel.trailingAnchor, constant: -16)
        ])
        return panel
    }
}
