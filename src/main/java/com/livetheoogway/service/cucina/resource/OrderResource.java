package com.livetheoogway.service.cucina.resource;

import com.livetheoogway.service.cucina.db.InMemoryOrderDao;
import com.livetheoogway.service.cucina.dto.CreateOrderRequest;
import com.livetheoogway.service.cucina.entity.Order;
import javax.validation.Valid;
import javax.ws.rs.Consumes;
import javax.ws.rs.GET;
import javax.ws.rs.NotFoundException;
import javax.ws.rs.POST;
import javax.ws.rs.Path;
import javax.ws.rs.PathParam;
import javax.ws.rs.Produces;
import javax.ws.rs.core.MediaType;

import java.util.Date;
import java.util.UUID;

@Path("/orders")
@Produces(MediaType.APPLICATION_JSON)
@Consumes(MediaType.APPLICATION_JSON)
public class OrderResource {

    private final InMemoryOrderDao orderDao;

    public OrderResource(final InMemoryOrderDao orderDao) {
        this.orderDao = orderDao;
    }

    @POST
    public Order createOrder(@Valid final CreateOrderRequest request) {
        final Order order = Order.builder()
                .orderId(UUID.randomUUID().toString())
                .customerName(request.getCustomerName())
                .item(request.getItem())
                .quantity(request.getQuantity())
                .createdAt(new Date())
                .build();
        return orderDao.save(order)
                .orElseThrow(() -> new RuntimeException("Failed to save order"));
    }

    @GET
    @Path("/{orderId}")
    public Order getOrder(@PathParam("orderId") final String orderId) {
        return orderDao.get(orderId)
                .orElseThrow(() -> new NotFoundException("Order not found: " + orderId));
    }
}
