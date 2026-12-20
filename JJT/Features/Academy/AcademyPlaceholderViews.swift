import SwiftUI

// MARK: - 学园占位页（票 41 仅提供可进入/可返回的壳，票 42/43 替换内容）

/// 教室页占位壳；票 42 将在此接入老师详情、合作绳模/约场与课程列表
struct AcademyClassroomView: View {

    let teacherUserId: Int64
    var onBack: (() -> Void)? = nil

    var body: some View {
        ZStack {
            Noir.noir.ignoresSafeArea()
            VStack(spacing: 0) {
                QuizTopBar(title: "教室", subtitle: "CLASSROOM", onBack: onBack)
                Rectangle().fill(Noir.goldLine).frame(height: 1)
                Spacer(minLength: 0)
                Text("教室页面建设中")
                    .font(.system(size: 13))
                    .foregroundStyle(Color.white.opacity(0.4))
                Spacer(minLength: 0)
            }
        }
        .jjtPageGestures()
    }
}

/// 课程收藏页占位壳；票 43 将在此接入收藏列表与筛选
struct CourseFavoritesView: View {

    var onBack: (() -> Void)? = nil

    var body: some View {
        ZStack {
            Noir.noir.ignoresSafeArea()
            VStack(spacing: 0) {
                QuizTopBar(title: "课程收藏", subtitle: "FAVORITES", onBack: onBack)
                Rectangle().fill(Noir.goldLine).frame(height: 1)
                Spacer(minLength: 0)
                Text("课程收藏页面建设中")
                    .font(.system(size: 13))
                    .foregroundStyle(Color.white.opacity(0.4))
                Spacer(minLength: 0)
            }
        }
        .jjtPageGestures()
    }
}
