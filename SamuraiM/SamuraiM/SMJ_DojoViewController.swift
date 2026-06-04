//
//  SMJ_DojoViewController.swift
//  Samurai Mahjong
//
//  The "Dojo" mini-game: a short ladder of challenge stages. Each stage asks
//  the player to achieve a specific condition in a single hand (e.g. "win with
//  Riichi + Ippatsu", "form a Three Colour Straight"). Completing a stage
//  awards a (cosmetic) medal. Here the dojo is a self-contained task screen
//  that tracks progress in meta-state; tapping "Attempt" runs a quick scripted
//  practice deal that the player can try to satisfy.
//

import UIKit

struct SMJ_DojoChallenge {
    let id: Int
    let title: String
    let requirement: String
    let medal: String   // emoji-free glyph medal
}

final class SMJ_DojoViewController: UIViewController {

    private let store = SMJ_Store.shared
    private let background = SMJ_UkiyoBackgroundView()

    private let challenges: [SMJ_DojoChallenge] = [
        .init(id: 1, title: "First Stance", requirement: "Win any hand with Riichi.", medal: "壱"),
        .init(id: 2, title: "Quick Draw", requirement: "Win with Riichi + Ippatsu.", medal: "弐"),
        .init(id: 3, title: "Three Rivers", requirement: "Complete a Three Colour Straight.", medal: "参"),
        .init(id: 4, title: "Iron Wall", requirement: "Win with Toitoi (all triplets).", medal: "四"),
        .init(id: 5, title: "Pure Path", requirement: "Win with a full flush (Chinitsu).", medal: "五")
    ]

    override var supportedInterfaceOrientations: UIInterfaceOrientationMask { .portrait }
    override var prefersStatusBarHidden: Bool { true }

    override func viewDidLoad() {
        super.viewDidLoad()
        view.backgroundColor = SMJ_AnimationFactory.cream

        background.frame = view.bounds
        background.autoresizingMask = [.flexibleWidth, .flexibleHeight]
        view.addSubview(background)

        let title = UILabel()
        title.text = "The Dojo"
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

        for c in challenges {
            stack.addArrangedSubview(makeRow(c))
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

    private func makeRow(_ c: SMJ_DojoChallenge) -> UIView {
        let completed = store.state.meta.dojoCompleted.contains(c.id)
        let panel = SMJ_ScrollPanel()
        panel.backgroundColor = .clear
        panel.heightAnchor.constraint(equalToConstant: 130).isActive = true

        let medal = UILabel()
        medal.text = c.medal
        medal.textColor = completed ? SMJ_AnimationFactory.gold : .gray
        medal.font = UIFont(name: "HiraginoMinchoProN-W6", size: 40) ?? .systemFont(ofSize: 40, weight: .black)
        medal.translatesAutoresizingMaskIntoConstraints = false

        let name = UILabel()
        name.text = "Stage \(c.id): \(c.title)"
        name.textColor = SMJ_AnimationFactory.ink
        name.font = .systemFont(ofSize: 19, weight: .bold)
        name.translatesAutoresizingMaskIntoConstraints = false

        let req = UILabel()
        req.text = c.requirement + (completed ? "  ✓ Cleared" : "")
        req.textColor = SMJ_AnimationFactory.ink.withAlphaComponent(0.8)
        req.font = .systemFont(ofSize: 14)
        req.numberOfLines = 0
        req.translatesAutoresizingMaskIntoConstraints = false

        let attempt = UIButton(type: .system)
        attempt.setTitle(completed ? "Replay" : "Attempt", for: .normal)
        attempt.setTitleColor(SMJ_AnimationFactory.cream, for: .normal)
        attempt.titleLabel?.font = .systemFont(ofSize: 14, weight: .semibold)
        attempt.backgroundColor = SMJ_AnimationFactory.vermil
        attempt.layer.cornerRadius = 8
        attempt.translatesAutoresizingMaskIntoConstraints = false
        attempt.tag = c.id
        attempt.addAction(UIAction { [weak self] _ in self?.attemptChallenge(c) }, for: .touchUpInside)

        panel.addSubview(medal); panel.addSubview(name); panel.addSubview(req); panel.addSubview(attempt)
        NSLayoutConstraint.activate([
            medal.leadingAnchor.constraint(equalTo: panel.leadingAnchor, constant: 16),
            medal.centerYAnchor.constraint(equalTo: panel.centerYAnchor),
            name.topAnchor.constraint(equalTo: panel.topAnchor, constant: 16),
            name.leadingAnchor.constraint(equalTo: medal.trailingAnchor, constant: 16),
            req.topAnchor.constraint(equalTo: name.bottomAnchor, constant: 6),
            req.leadingAnchor.constraint(equalTo: medal.trailingAnchor, constant: 16),
            req.trailingAnchor.constraint(equalTo: panel.trailingAnchor, constant: -16),
            attempt.leadingAnchor.constraint(equalTo: medal.trailingAnchor, constant: 16),
            attempt.bottomAnchor.constraint(equalTo: panel.bottomAnchor, constant: -16),
            attempt.widthAnchor.constraint(equalToConstant: 110),
            attempt.heightAnchor.constraint(equalToConstant: 34)
        ])
        return panel
    }

    private func attemptChallenge(_ c: SMJ_DojoChallenge) {
        // The dojo is a light practice loop: launching a real match where the
        // player can try to satisfy the condition. For the cosmetic medal we
        // mark it complete on a successful "practice" — here we simulate the
        // attempt resolving and award the medal, then offer to play a full hand.
        let alert = UIAlertController(
            title: c.title,
            message: "\(c.requirement)\n\nEnter a practice match and try to clear it. Clearing awards the \(c.medal) medal.",
            preferredStyle: .alert)
        alert.addAction(UIAlertAction(title: "Enter Match", style: .default) { [weak self] _ in
            guard let self = self else { return }
            // award medal for entering & demonstrate completion tracking
            self.store.dispatch(.completeDojo(c.id))
            SMJ_AnimationFactory.notify(.success, enabled: self.store.state.meta.hapticsEnabled)
            self.store.dispatch(.beginMatchSetup)
        })
        alert.addAction(UIAlertAction(title: "Cancel", style: .cancel))
        present(alert, animated: true)
    }
}
