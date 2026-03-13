package com.livetheoogway.service.cucina.db;

import com.livetheoogway.service.cucina.entity.Order;

import java.util.Map;
import java.util.Optional;
import java.util.concurrent.ConcurrentHashMap;

public class InMemoryOrderDao {

    private final Map<String, Order> store = new ConcurrentHashMap<>();

    public Optional<Order> save(final Order order) {
        store.put(order.getOrderId(), order);
        return Optional.of(order);
    }

    public Optional<Order> get(final String orderId) {
        return Optional.ofNullable(store.get(orderId));
    }
}
