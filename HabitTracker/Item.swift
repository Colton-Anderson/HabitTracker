//
//  Item.swift
//  HabitTracker
//
//  Created by Colton Anderson on 12/1/26.
//

import Foundation
import SwiftData

@Model
final class Item {
    var timestamp: Date
    
    init(timestamp: Date) {
        self.timestamp = timestamp
    }
}
